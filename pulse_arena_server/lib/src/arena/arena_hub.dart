import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import 'rules.dart';

/// Cached proof that a player belongs to a room, so the high-frequency
/// calls (taps, reactions) don't hit the database every time.
class _PlayerAuth {
  _PlayerAuth(this.tokenHash, this.team, this.nickname);

  final String tokenHash;
  final int team;
  final String nickname;
}

/// In-memory state for one live room. The database is the source of truth
/// for everything that matters after the moment (rooms, players, scores,
/// answers). Memory only holds what changes many times a second.
class _RoomRuntime {
  _RoomRuntime(this.code);

  final String code;

  Timer? roundTimer;
  Timer? tugTicker;
  Timer? cleanupTimer;

  bool tugActive = false;
  DateTime? tugStartsAt;
  DateTime? tugEndsAt;
  int tugRed = 0;
  int tugBlue = 0;
  bool tugDirty = false;

  /// Player id to number of open live connections.
  final online = <int, int>{};
  final auth = <int, _PlayerAuth>{};
  final lastTapAt = <int, DateTime>{};
  final lastReactAt = <int, DateTime>{};
  DateTime? lastVoiceAt;

  /// Spoken question audio, keyed by language and text.
  final ttsCache = <String, List<int>>{};

  bool closed = false;

  int get onlineCount => online.values.where((c) => c > 0).length;

  void stopTimers() {
    roundTimer?.cancel();
    tugTicker?.cancel();
    roundTimer = null;
    tugTicker = null;
    tugActive = false;
  }

  void dispose() {
    stopTimers();
    cleanupTimer?.cancel();
    cleanupTimer = null;
  }
}

/// The live game engine. One instance per server.
///
/// State changes for a room are serialized with a per-room lock, so a host
/// pressing "next" and the round timer firing at the same moment can never
/// both advance the room.
class ArenaHub {
  ArenaHub._();

  static final ArenaHub instance = ArenaHub._();

  final _random = Random.secure();
  final _rooms = <String, _RoomRuntime>{};
  final _locks = <String, Future<void>>{};

  /// The message channel every screen in a room listens to.
  static String channelFor(String code) => 'pulse-arena/$code';

  _RoomRuntime _rt(String code) =>
      _rooms.putIfAbsent(code, () => _RoomRuntime(code));

  // ---------------------------------------------------------------------------
  // Tokens, codes and locking
  // ---------------------------------------------------------------------------

  String _newToken() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static String hashToken(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  /// Constant-time comparison of two hex hashes.
  static bool _sameHash(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  String _newCode() => List.generate(
        Rules.codeLength,
        (_) => Rules.codeAlphabet[_random.nextInt(Rules.codeAlphabet.length)],
      ).join();

  /// Runs [action] after every earlier action for the same room has finished.
  Future<T> _locked<T>(String code, Future<T> Function() action) {
    final previous = _locks[code] ?? Future<void>.value();
    final done = Completer<void>();
    _locks[code] = done.future;
    return previous.then((_) => action()).whenComplete(() {
      done.complete();
      if (identical(_locks[code], done.future)) {
        _locks.remove(code);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Loading and authorization
  // ---------------------------------------------------------------------------

  Future<ArenaRoom> requireRoom(Session session, String rawCode) async {
    final code = Rules.normalizeCode(rawCode);
    final room = await ArenaRoom.db.findFirstRow(
      session,
      where: (t) => t.code.equals(code),
    );
    if (room == null) {
      throw ArenaException(
        message: 'Room "$code" was not found. Check the code on the big screen.',
      );
    }
    return room;
  }

  Future<ArenaRoom> requireHost(
    Session session,
    String rawCode,
    String hostToken,
  ) async {
    final room = await requireRoom(session, rawCode);
    if (!_sameHash(hashToken(hostToken), room.hostTokenHash)) {
      throw ArenaException(message: 'Only the host of this room can do that.');
    }
    return room;
  }

  Future<ArenaPlayer> _requirePlayer(
    Session session,
    ArenaRoom room,
    int playerId,
    String token,
  ) async {
    final player = await ArenaPlayer.db.findFirstRow(
      session,
      where: (t) => t.id.equals(playerId) & t.roomId.equals(room.id!),
    );
    if (player == null || !_sameHash(hashToken(token), player.tokenHash)) {
      throw ArenaException(
        message: 'You are not in this room any more. Join again.',
      );
    }
    _rt(room.code).auth[player.id!] =
        _PlayerAuth(player.tokenHash, player.team, player.nickname);
    return player;
  }

  /// Fast player check for taps and reactions, backed by a cache.
  Future<_PlayerAuth> _authPlayer(
    Session session,
    String code,
    int playerId,
    String token,
  ) async {
    final rt = _rt(code);
    var auth = rt.auth[playerId];
    if (auth == null) {
      final room = await requireRoom(session, code);
      final player = await _requirePlayer(session, room, playerId, token);
      auth = _PlayerAuth(player.tokenHash, player.team, player.nickname);
    }
    if (!_sameHash(hashToken(token), auth.tokenHash)) {
      throw ArenaException(
        message: 'You are not in this room any more. Join again.',
      );
    }
    return auth;
  }

  Future<ArenaRound?> _roundAt(
    Session session,
    ArenaRoom room,
    int index, {
    Transaction? transaction,
  }) {
    return ArenaRound.db.findFirstRow(
      session,
      where: (t) => t.roomId.equals(room.id!) & t.orderIndex.equals(index),
      transaction: transaction,
    );
  }

  // ---------------------------------------------------------------------------
  // Rooms
  // ---------------------------------------------------------------------------

  Future<HostSession> createRoom(
    Session session, {
    required String title,
    required String language,
    required List<RoundDraft> drafts,
  }) async {
    final rounds = Rules.validateDeck(drafts);
    final cleanTitle = Rules.cleanText(
      title,
      maxLength: Rules.maxTitleLength,
      fallback: 'PulseArena Live',
    );
    final lang = Rules.normalizeLanguage(language);

    await _purgeExpiredRooms(session);

    final token = _newToken();
    final now = DateTime.now().toUtc();

    for (var attempt = 0; attempt < 12; attempt++) {
      final code = _newCode();
      final taken = await ArenaRoom.db.count(
        session,
        where: (t) => t.code.equals(code),
      );
      if (taken > 0) continue;

      final room = await session.db.transaction((transaction) async {
        final inserted = await ArenaRoom.db.insertRow(
          session,
          ArenaRoom(
            code: code,
            title: cleanTitle,
            hostTokenHash: hashToken(token),
            phase: RoomPhase.lobby,
            currentRound: -1,
            language: lang,
            tugRed: 0,
            tugBlue: 0,
            createdAt: now,
          ),
          transaction: transaction,
        );
        if (rounds.isNotEmpty) {
          await ArenaRound.db.insert(
            session,
            [
              for (var i = 0; i < rounds.length; i++)
                ArenaRound(
                  roomId: inserted.id!,
                  orderIndex: i,
                  kind: rounds[i].kind,
                  prompt: rounds[i].prompt,
                  options: rounds[i].options,
                  correctIndex: rounds[i].correctIndex,
                  timeLimitSeconds: rounds[i].timeLimitSeconds,
                ),
            ],
            transaction: transaction,
          );
        }
        return inserted;
      });

      session.log('PulseArena room ${room.code} created, ${rounds.length} rounds.');
      return HostSession(
        roomCode: room.code,
        hostToken: token,
        title: room.title,
        language: room.language,
      );
    }
    throw ArenaException(message: 'Could not find a free room code. Try again.');
  }

  /// Deletes rooms that ended a while ago or were abandoned. Players, rounds
  /// and answers go with them (cascading deletes).
  Future<void> _purgeExpiredRooms(Session session) async {
    final now = DateTime.now().toUtc();
    final endedBefore = now.subtract(Rules.endedRoomTtl);
    final createdBefore = now.subtract(Rules.staleRoomTtl);
    final expired = await ArenaRoom.db.find(
      session,
      where: (t) => (t.endedAt < endedBefore) | (t.createdAt < createdBefore),
      limit: 50,
    );
    if (expired.isEmpty) return;
    await ArenaRoom.db.delete(session, expired);
    for (final room in expired) {
      _rooms.remove(room.code)?.dispose();
    }
    session.log('PulseArena purged ${expired.length} expired rooms.');
  }

  /// Adds a round to a room. With [playNext] it is played right after the
  /// current round, which is how the host adds a question by voice mid-game.
  Future<int> addRound(
    Session session,
    String rawCode,
    String hostToken,
    RoundDraft draft, {
    required bool playNext,
  }) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<int>(code, () async {
      final room = await requireHost(session, code, hostToken);
      if (room.phase == RoomPhase.ended) {
        throw ArenaException(message: 'This room has ended.');
      }
      final rounds = await ArenaRound.db.find(
        session,
        where: (t) => t.roomId.equals(room.id!),
        orderBy: (t) => t.orderIndex,
      );
      if (rounds.length >= Rules.maxRounds) {
        throw ArenaException(
          message: 'A room can have at most ${Rules.maxRounds} rounds.',
        );
      }
      final round = Rules.validateRound(draft, rounds.length);
      final position = playNext
          ? min(room.currentRound + 1, rounds.length)
          : rounds.length;

      await session.db.transaction((transaction) async {
        // Shift later rounds down one place, last first, so the unique
        // (room, order) index never sees a duplicate.
        final later = rounds.where((r) => r.orderIndex >= position).toList()
          ..sort((a, b) => b.orderIndex.compareTo(a.orderIndex));
        for (final r in later) {
          r.orderIndex += 1;
          await ArenaRound.db.updateRow(
            session,
            r,
            columns: (t) => [t.orderIndex],
            transaction: transaction,
          );
        }
        await ArenaRound.db.insertRow(
          session,
          ArenaRound(
            roomId: room.id!,
            orderIndex: position,
            kind: round.kind,
            prompt: round.prompt,
            options: round.options,
            correctIndex: round.correctIndex,
            timeLimitSeconds: round.timeLimitSeconds,
          ),
          transaction: transaction,
        );
      });

      await _broadcastSnapshot(session, code);
      return rounds.length + 1;
    });
  }

  // ---------------------------------------------------------------------------
  // Players
  // ---------------------------------------------------------------------------

  Future<PlayerSession> join(
    Session session,
    String rawCode,
    String rawNickname,
    String rawAvatar,
  ) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<PlayerSession>(code, () async {
      final room = await requireRoom(session, code);
      if (room.phase == RoomPhase.ended) {
        throw ArenaException(
          message: 'This room has ended. Ask the host for a new code.',
        );
      }
      final nickname = Rules.cleanNickname(rawNickname);
      final avatar = Rules.avatars.contains(rawAvatar)
          ? rawAvatar
          : Rules.avatars[_random.nextInt(Rules.avatars.length)];

      final players = await ArenaPlayer.db.find(
        session,
        where: (t) => t.roomId.equals(room.id!),
      );
      if (players.length >= Rules.maxPlayers) {
        throw ArenaException(message: 'This room is full.');
      }
      final lower = nickname.toLowerCase();
      if (players.any((p) => p.nickname.toLowerCase() == lower)) {
        throw ArenaException(
          message: '"$nickname" is taken in this room. Try another nickname.',
        );
      }

      // Balance the teams for tug of war.
      final reds = players.where((p) => p.team == 0).length;
      final team = reds <= players.length - reds ? 0 : 1;

      final token = _newToken();
      final player = await ArenaPlayer.db.insertRow(
        session,
        ArenaPlayer(
          roomId: room.id!,
          nickname: nickname,
          avatar: avatar,
          team: team,
          score: 0,
          streak: 0,
          lastPoints: 0,
          tokenHash: hashToken(token),
          joinedAt: DateTime.now().toUtc(),
        ),
      );
      _rt(code).auth[player.id!] =
          _PlayerAuth(player.tokenHash, player.team, player.nickname);

      await _broadcastSnapshot(session, code);

      return PlayerSession(
        roomCode: code,
        playerId: player.id!,
        playerToken: token,
        nickname: player.nickname,
        avatar: player.avatar,
        team: player.team,
      );
    });
  }

  Future<PlayerSession> rejoin(
    Session session,
    String rawCode,
    int playerId,
    String token,
  ) async {
    final room = await requireRoom(session, rawCode);
    final player = await _requirePlayer(session, room, playerId, token);
    return PlayerSession(
      roomCode: room.code,
      playerId: player.id!,
      playerToken: token,
      nickname: player.nickname,
      avatar: player.avatar,
      team: player.team,
    );
  }

  Future<void> kick(
    Session session,
    String rawCode,
    String hostToken,
    int playerId,
  ) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<void>(code, () async {
      final room = await requireHost(session, code, hostToken);
      await ArenaPlayer.db.deleteWhere(
        session,
        where: (t) => t.id.equals(playerId) & t.roomId.equals(room.id!),
      );
      final rt = _rt(code);
      rt.auth.remove(playerId);
      rt.online.remove(playerId);
      await _broadcastSnapshot(session, code);
    });
  }

  // ---------------------------------------------------------------------------
  // Presence
  // ---------------------------------------------------------------------------

  /// Called when a player's phone opens the live stream.
  Future<bool> markOnline(
    Session session,
    String code,
    int playerId,
    String token,
  ) async {
    try {
      await _authPlayer(session, code, playerId, token);
    } on ArenaException {
      return false;
    }
    final rt = _rt(code);
    rt.online[playerId] = (rt.online[playerId] ?? 0) + 1;
    await _broadcastSnapshot(session, code);
    return true;
  }

  /// Called when a player's live stream closes.
  void markOffline(String code, int playerId) {
    final rt = _rooms[code];
    if (rt == null) return;
    final left = (rt.online[playerId] ?? 1) - 1;
    if (left <= 0) {
      rt.online.remove(playerId);
    } else {
      rt.online[playerId] = left;
    }
    if (!rt.closed) unawaited(_broadcastInBackground(code));
  }

  // ---------------------------------------------------------------------------
  // Game flow
  // ---------------------------------------------------------------------------

  /// The host's "next" button. Moves the room one step forward:
  /// lobby > question > reveal > leaderboard > next question ... > ended.
  Future<void> advance(Session session, String rawCode, String hostToken) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<void>(code, () async {
      final room = await requireHost(session, code, hostToken);
      final roundCount = await ArenaRound.db.count(
        session,
        where: (t) => t.roomId.equals(room.id!),
      );

      switch (room.phase) {
        case RoomPhase.lobby:
          if (roundCount == 0) {
            throw ArenaException(message: 'Add at least one round first.');
          }
          await _startRound(session, room, 0);
        case RoomPhase.question:
          await _closeRound(session, room);
        case RoomPhase.reveal:
          final round = await _roundAt(session, room, room.currentRound);
          if (round?.kind == RoundKind.quiz) {
            await _setPhase(session, room, RoomPhase.leaderboard);
          } else {
            await _nextOrEnd(session, room, roundCount);
          }
        case RoomPhase.tug:
          await _finishTug(session, room);
        case RoomPhase.tugResult:
          await _setPhase(session, room, RoomPhase.leaderboard);
        case RoomPhase.leaderboard:
          await _nextOrEnd(session, room, roundCount);
        case RoomPhase.ended:
          break;
      }
    });
  }

  Future<void> endGame(Session session, String rawCode, String hostToken) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<void>(code, () async {
      final room = await requireHost(session, code, hostToken);
      if (room.phase != RoomPhase.ended) await _endRoom(session, room);
    });
  }

  /// Deletes the room now and tells every screen it is gone.
  Future<void> closeRoom(Session session, String rawCode, String hostToken) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<void>(code, () async {
      final room = await requireHost(session, code, hostToken);
      final rt = _rt(code);
      rt.closed = true;
      rt.dispose();
      await session.messages.postMessage(
        channelFor(code),
        ArenaEvent(type: ArenaEventType.closed),
      );
      await ArenaRoom.db.deleteRow(session, room);
      _rooms.remove(code);
    });
  }

  Future<void> _nextOrEnd(Session session, ArenaRoom room, int roundCount) {
    final next = room.currentRound + 1;
    if (next < roundCount) return _startRound(session, room, next);
    return _endRoom(session, room);
  }

  Future<void> _setPhase(Session session, ArenaRoom room, RoomPhase phase) async {
    room.phase = phase;
    await ArenaRoom.db.updateRow(session, room, columns: (t) => [t.phase]);
    await _broadcastSnapshot(session, room.code);
  }

  Future<void> _startRound(Session session, ArenaRoom room, int index) async {
    final round = await _roundAt(session, room, index);
    if (round == null) return _endRoom(session, room);

    final now = DateTime.now().toUtc();
    final isTug = round.kind == RoundKind.tug;
    final startsAt = isTug ? now.add(Rules.tugCountdown) : now;
    final endsAt = startsAt.add(Duration(seconds: round.timeLimitSeconds));

    room
      ..phase = isTug ? RoomPhase.tug : RoomPhase.question
      ..currentRound = index
      ..roundStartedAt = startsAt
      ..roundEndsAt = endsAt
      ..tugRed = 0
      ..tugBlue = 0;

    await session.db.transaction((transaction) async {
      await ArenaPlayer.db.updateWhere(
        session,
        columnValues: (t) => [t.lastPoints(0)],
        where: (t) => t.roomId.equals(room.id!),
        transaction: transaction,
        noReturn: true,
      );
      await ArenaRoom.db.updateRow(session, room, transaction: transaction);
    });

    final rt = _rt(room.code);
    if (isTug) {
      rt
        ..tugRed = 0
        ..tugBlue = 0
        ..tugStartsAt = startsAt
        ..tugEndsAt = endsAt
        ..tugDirty = false
        ..tugActive = true;
      _startTugTicker(room.code);
    }
    _scheduleRoundEnd(room.code, index, room.phase, endsAt);
    await _broadcastSnapshot(session, room.code);
  }

  /// Closes a quiz or poll: scores every player, then reveals.
  Future<void> _closeRound(Session session, ArenaRoom room) async {
    final rt = _rt(room.code);
    rt.roundTimer?.cancel();

    final round = await _roundAt(session, room, room.currentRound);
    if (round == null) return _endRoom(session, room);

    final answers = await ArenaAnswer.db.find(
      session,
      where: (t) => t.roundId.equals(round.id!),
    );
    final players = await ArenaPlayer.db.find(
      session,
      where: (t) => t.roomId.equals(room.id!),
    );
    final byPlayer = {for (final a in answers) a.playerId: a};
    final limitMs = round.timeLimitSeconds * 1000;
    final scoredAnswers = <ArenaAnswer>[];

    for (final player in players) {
      final answer = byPlayer[player.id];
      var points = 0;
      if (round.kind == RoundKind.quiz) {
        if (answer != null && answer.choiceIndex == round.correctIndex) {
          points = Rules.quizPoints(
            msTaken: answer.msTaken,
            limitMs: limitMs,
            streakBefore: player.streak,
          );
          player.streak += 1;
        } else {
          player.streak = 0;
        }
      } else if (round.kind == RoundKind.poll && answer != null) {
        points = Rules.pollPoints;
      }
      player
        ..score += points
        ..lastPoints = points;
      if (answer != null) {
        answer.points = points;
        scoredAnswers.add(answer);
      }
    }

    room.phase = RoomPhase.reveal;
    await session.db.transaction((transaction) async {
      if (players.isNotEmpty) {
        await ArenaPlayer.db.update(
          session,
          players,
          columns: (t) => [t.score, t.streak, t.lastPoints],
          transaction: transaction,
        );
      }
      if (scoredAnswers.isNotEmpty) {
        await ArenaAnswer.db.update(
          session,
          scoredAnswers,
          columns: (t) => [t.points],
          transaction: transaction,
        );
      }
      await ArenaRoom.db.updateRow(
        session,
        room,
        columns: (t) => [t.phase],
        transaction: transaction,
      );
    });

    await _broadcastSnapshot(session, room.code);
  }

  /// Ends a tug-of-war round and gives the winning team its points.
  Future<void> _finishTug(Session session, ArenaRoom room) async {
    final rt = _rt(room.code);
    rt.stopTimers();
    final red = rt.tugRed;
    final blue = rt.tugBlue;
    final winner = red == blue ? -1 : (red > blue ? 0 : 1);

    final players = await ArenaPlayer.db.find(
      session,
      where: (t) => t.roomId.equals(room.id!),
    );
    for (final player in players) {
      final points = winner == -1
          ? Rules.tugTiePoints
          : (player.team == winner ? Rules.tugWinPoints : 0);
      player
        ..score += points
        ..lastPoints = points;
    }

    room
      ..phase = RoomPhase.tugResult
      ..tugRed = red
      ..tugBlue = blue;

    await session.db.transaction((transaction) async {
      if (players.isNotEmpty) {
        await ArenaPlayer.db.update(
          session,
          players,
          columns: (t) => [t.score, t.lastPoints],
          transaction: transaction,
        );
      }
      await ArenaRoom.db.updateRow(
        session,
        room,
        columns: (t) => [t.phase, t.tugRed, t.tugBlue],
        transaction: transaction,
      );
    });

    await _broadcastSnapshot(session, room.code);
  }

  Future<void> _endRoom(Session session, ArenaRoom room) async {
    final rt = _rt(room.code);
    rt.stopTimers();
    room
      ..phase = RoomPhase.ended
      ..endedAt = DateTime.now().toUtc();
    await ArenaRoom.db.updateRow(
      session,
      room,
      columns: (t) => [t.phase, t.endedAt],
    );
    await _broadcastSnapshot(session, room.code);

    // The moment is over: delete the room's data after a while.
    final code = room.code;
    rt.cleanupTimer?.cancel();
    rt.cleanupTimer = Timer(Rules.endedRoomTtl, () {
      unawaited(_deleteInBackground(code));
    });
  }

  // ---------------------------------------------------------------------------
  // Player actions
  // ---------------------------------------------------------------------------

  Future<void> answer(
    Session session,
    String rawCode,
    int playerId,
    String token,
    int choiceIndex,
  ) {
    final code = Rules.normalizeCode(rawCode);
    return _locked<void>(code, () async {
      final room = await requireRoom(session, code);
      final player = await _requirePlayer(session, room, playerId, token);
      if (room.phase != RoomPhase.question) {
        throw ArenaException(message: 'Too late, this question is closed.');
      }
      final now = DateTime.now().toUtc();
      final endsAt = room.roundEndsAt;
      if (endsAt != null && now.isAfter(endsAt.add(Rules.answerGrace))) {
        throw ArenaException(message: 'Too late, time is up.');
      }
      final round = await _roundAt(session, room, room.currentRound);
      if (round == null) {
        throw ArenaException(message: 'This question is no longer open.');
      }
      if (choiceIndex < 0 || choiceIndex >= round.options.length) {
        throw ArenaException(message: 'That option does not exist.');
      }
      final already = await ArenaAnswer.db.count(
        session,
        where: (t) => t.roundId.equals(round.id!) & t.playerId.equals(player.id!),
      );
      if (already > 0) {
        throw ArenaException(message: 'You already answered this one.');
      }

      final startedAt = room.roundStartedAt ?? now;
      final limitMs = round.timeLimitSeconds * 1000;
      final msTaken = min(max(now.difference(startedAt).inMilliseconds, 0), limitMs);

      await ArenaAnswer.db.insertRow(
        session,
        ArenaAnswer(
          roundId: round.id!,
          playerId: player.id!,
          choiceIndex: choiceIndex,
          msTaken: msTaken,
          points: 0,
          answeredAt: now,
        ),
      );

      final answers = await ArenaAnswer.db.find(
        session,
        where: (t) => t.roundId.equals(round.id!),
      );
      await session.messages.postMessage(
        channelFor(code),
        ArenaEvent(
          type: ArenaEventType.progress,
          answeredCount: answers.length,
          // Live bars only for polls: a quiz must not leak the answer.
          liveCounts: round.kind == RoundKind.poll
              ? countChoices(answers, round.options.length)
              : null,
        ),
      );

      // Everyone who is here has answered: reveal right away.
      final rt = _rt(code);
      final totalPlayers = await ArenaPlayer.db.count(
        session,
        where: (t) => t.roomId.equals(room.id!),
      );
      final expected = rt.onlineCount > 0 ? rt.onlineCount : totalPlayers;
      if (expected > 0 && answers.length >= expected) {
        await _closeRound(session, room);
      }
    });
  }

  /// A batch of tug-of-war taps. Called a few times a second per phone, so
  /// it only touches memory; totals are pushed by the ticker.
  Future<void> tap(
    Session session,
    String rawCode,
    int playerId,
    String token,
    int count,
  ) async {
    final code = Rules.normalizeCode(rawCode);
    final rt = _rt(code);
    if (!rt.tugActive) return;
    final now = DateTime.now().toUtc();
    final startsAt = rt.tugStartsAt;
    final endsAt = rt.tugEndsAt;
    if (startsAt == null || endsAt == null) return;
    if (now.isBefore(startsAt) || now.isAfter(endsAt)) return;

    final auth = await _authPlayer(session, code, playerId, token);
    final last = rt.lastTapAt[playerId];
    if (last != null && now.difference(last) < Rules.minTapInterval) return;
    rt.lastTapAt[playerId] = now;

    final pulls = min(max(count, 0), Rules.maxTapsPerBatch);
    if (pulls == 0) return;
    if (auth.team == 0) {
      rt.tugRed += pulls;
    } else {
      rt.tugBlue += pulls;
    }
    rt.tugDirty = true;
  }

  Future<void> react(
    Session session,
    String rawCode,
    int playerId,
    String token,
    String emoji,
  ) async {
    if (!Rules.reactions.contains(emoji)) {
      throw ArenaException(message: 'Unknown reaction.');
    }
    final code = Rules.normalizeCode(rawCode);
    final rt = _rt(code);
    if (rt.closed) return;
    final auth = await _authPlayer(session, code, playerId, token);
    final now = DateTime.now();
    final last = rt.lastReactAt[playerId];
    if (last != null && now.difference(last) < Rules.minReactInterval) return;
    rt.lastReactAt[playerId] = now;
    await session.messages.postMessage(
      channelFor(code),
      ArenaEvent(
        type: ArenaEventType.reaction,
        reaction: ReactionView(
          emoji: emoji,
          nickname: auth.nickname,
          team: auth.team,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Voice helpers
  // ---------------------------------------------------------------------------

  /// One voice request per room every 2 seconds, so the Gnani key can't be
  /// drained by a stuck button.
  bool allowVoiceCall(String code) {
    final rt = _rt(Rules.normalizeCode(code));
    final now = DateTime.now();
    final last = rt.lastVoiceAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return false;
    }
    rt.lastVoiceAt = now;
    return true;
  }

  List<int>? cachedSpeech(String code, String key) =>
      _rt(Rules.normalizeCode(code)).ttsCache[key];

  void cacheSpeech(String code, String key, List<int> audio) {
    final cache = _rt(Rules.normalizeCode(code)).ttsCache;
    if (cache.length >= 40) cache.remove(cache.keys.first);
    cache[key] = audio;
  }

  // ---------------------------------------------------------------------------
  // Snapshots and broadcasting
  // ---------------------------------------------------------------------------

  static List<int> countChoices(List<ArenaAnswer> answers, int optionCount) {
    final counts = List<int>.filled(optionCount, 0);
    for (final a in answers) {
      if (a.choiceIndex >= 0 && a.choiceIndex < optionCount) {
        counts[a.choiceIndex]++;
      }
    }
    return counts;
  }

  Future<RoomSnapshot> buildSnapshot(Session session, String rawCode) async {
    final room = await requireRoom(session, rawCode);
    final rt = _rt(room.code);

    final players = await ArenaPlayer.db.find(
      session,
      where: (t) => t.roomId.equals(room.id!),
      orderByList: (t) => [t.score.desc(), t.joinedAt],
    );
    final roundCount = await ArenaRound.db.count(
      session,
      where: (t) => t.roomId.equals(room.id!),
    );

    RoundView? roundView;
    var answeredCount = 0;
    if (room.currentRound >= 0) {
      final round = await _roundAt(session, room, room.currentRound);
      if (round != null) {
        final answers = round.kind == RoundKind.tug
            ? <ArenaAnswer>[]
            : await ArenaAnswer.db.find(
                session,
                where: (t) => t.roundId.equals(round.id!),
              );
        answeredCount = answers.length;
        final questionOpen = room.phase == RoomPhase.question;
        final showCounts = round.kind == RoundKind.poll || !questionOpen;
        roundView = RoundView(
          index: round.orderIndex,
          total: roundCount,
          kind: round.kind,
          prompt: round.prompt,
          options: round.options,
          timeLimitSeconds: round.timeLimitSeconds,
          startedAt: room.roundStartedAt,
          endsAt: room.roundEndsAt,
          correctIndex: !questionOpen && round.kind == RoundKind.quiz
              ? round.correctIndex
              : null,
          counts: showCounts && round.kind != RoundKind.tug
              ? countChoices(answers, round.options.length)
              : null,
        );
      }
    }

    TugState? tug;
    if (room.phase == RoomPhase.tug) {
      tug = TugState(
        red: rt.tugRed,
        blue: rt.tugBlue,
        startsAt: room.roundStartedAt,
        endsAt: room.roundEndsAt,
      );
    } else if (room.phase == RoomPhase.tugResult) {
      tug = TugState(
        red: room.tugRed,
        blue: room.tugBlue,
        startsAt: room.roundStartedAt,
        endsAt: room.roundEndsAt,
      );
    }

    return RoomSnapshot(
      code: room.code,
      title: room.title,
      language: room.language,
      phase: room.phase,
      players: [
        for (final p in players)
          PlayerView(
            id: p.id!,
            nickname: p.nickname,
            avatar: p.avatar,
            team: p.team,
            score: p.score,
            streak: p.streak,
            lastPoints: p.lastPoints,
            online: (rt.online[p.id] ?? 0) > 0,
          ),
      ],
      round: roundView,
      roundCount: roundCount,
      answeredCount: answeredCount,
      tug: tug,
      serverTime: DateTime.now().toUtc(),
    );
  }

  Future<void> _broadcastSnapshot(Session session, String code) async {
    final snapshot = await buildSnapshot(session, code);
    await session.messages.postMessage(
      channelFor(snapshot.code),
      ArenaEvent(type: ArenaEventType.snapshot, snapshot: snapshot),
    );
  }

  void _startTugTicker(String code) {
    final rt = _rt(code);
    rt.tugTicker?.cancel();
    rt.tugTicker = Timer.periodic(Rules.tugTick, (_) {
      if (!rt.tugActive || !rt.tugDirty) return;
      rt.tugDirty = false;
      unawaited(
        _postInBackground(
          code,
          ArenaEvent(
            type: ArenaEventType.tug,
            tug: TugState(
              red: rt.tugRed,
              blue: rt.tugBlue,
              startsAt: rt.tugStartsAt,
              endsAt: rt.tugEndsAt,
            ),
          ),
        ),
      );
    });
  }

  void _scheduleRoundEnd(
    String code,
    int roundIndex,
    RoomPhase phase,
    DateTime endsAt,
  ) {
    final rt = _rt(code);
    rt.roundTimer?.cancel();
    var delay = endsAt.difference(DateTime.now().toUtc()) + Rules.timerSlack;
    if (delay.isNegative) delay = Duration.zero;
    rt.roundTimer = Timer(delay, () {
      unawaited(_onRoundTimer(code, roundIndex, phase));
    });
  }

  Future<void> _onRoundTimer(String code, int roundIndex, RoomPhase phase) async {
    try {
      await Serverpod.instance.withSession<void>(
        (session) => _locked<void>(code, () async {
          final room = await ArenaRoom.db.findFirstRow(
            session,
            where: (t) => t.code.equals(code),
          );
          // The host may already have moved on.
          if (room == null ||
              room.phase != phase ||
              room.currentRound != roundIndex) {
            return;
          }
          if (phase == RoomPhase.tug) {
            await _finishTug(session, room);
          } else {
            await _closeRound(session, room);
          }
        }),
        enableLogging: false,
      );
    } catch (e, stackTrace) {
      stderr.writeln('PulseArena: round timer failed for $code: $e\n$stackTrace');
    }
  }

  Future<void> _postInBackground(String code, ArenaEvent event) async {
    try {
      await Serverpod.instance.internalSession.messages.postMessage(
        channelFor(code),
        event,
      );
    } catch (e) {
      stderr.writeln('PulseArena: could not post to $code: $e');
    }
  }

  Future<void> _broadcastInBackground(String code) async {
    try {
      await Serverpod.instance.withSession<void>(
        (session) => _broadcastSnapshot(session, code),
        enableLogging: false,
      );
    } on ArenaException {
      // The room was deleted meanwhile. Nothing to tell anyone.
    } catch (e) {
      stderr.writeln('PulseArena: snapshot failed for $code: $e');
    }
  }

  Future<void> _deleteInBackground(String code) async {
    try {
      await Serverpod.instance.withSession<void>(
        (session) async {
          await ArenaRoom.db.deleteWhere(
            session,
            where: (t) => t.code.equals(code),
          );
        },
        enableLogging: false,
      );
      _rooms.remove(code)?.dispose();
    } catch (e) {
      stderr.writeln('PulseArena: cleanup failed for $code: $e');
    }
  }
}
