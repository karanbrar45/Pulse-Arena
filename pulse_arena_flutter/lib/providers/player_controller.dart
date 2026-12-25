import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../core/client.dart';
import '../core/session_store.dart';

class PlayerState {
  const PlayerState({
    this.session,
    this.busy = false,
    this.error,
    this.answers = const {},
    this.myTaps = 0,
  });

  final PlayerSession? session;
  final bool busy;
  final String? error;

  /// Round index to the option this phone picked.
  final Map<int, int> answers;

  /// Taps this phone made in the current tug-of-war.
  final int myTaps;

  PlayerState copyWith({
    PlayerSession? session,
    bool clearSession = false,
    bool? busy,
    String? error,
    bool clearError = false,
    Map<int, int>? answers,
    int? myTaps,
  }) {
    return PlayerState(
      session: clearSession ? null : (session ?? this.session),
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      answers: answers ?? this.answers,
      myTaps: myTaps ?? this.myTaps,
    );
  }
}

/// The player's side: joining, answering, tapping and reacting.
class PlayerController extends Notifier<PlayerState> {
  Timer? _tapFlush;
  int _unsentTaps = 0;

  @override
  PlayerState build() {
    ref.onDispose(() => _tapFlush?.cancel());
    return const PlayerState();
  }

  Future<bool> join(String code, String nickname, String avatar) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final session = await client.player.join(code, nickname, avatar);
      await SessionStore.savePlayer(session);
      state = PlayerState(session: session);
      return true;
    } on ArenaException catch (e) {
      state = state.copyWith(busy: false, error: e.message);
    } catch (_) {
      state = state.copyWith(
        busy: false,
        error: 'Could not reach the server. Check your internet and try again.',
      );
    }
    return false;
  }

  /// Puts this phone back in its room after a refresh. Returns false if the
  /// saved session is gone or belongs to another room.
  Future<bool> restore({String? onlyForCode}) async {
    final saved = await SessionStore.loadPlayer();
    if (saved == null) return false;
    if (onlyForCode != null && saved.roomCode != onlyForCode) return false;
    try {
      final session = await client.player.rejoin(
        saved.roomCode,
        saved.playerId,
        saved.playerToken,
      );
      state = PlayerState(session: session);
      return true;
    } on ArenaException {
      await SessionStore.clearPlayer();
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> answer(int roundIndex, int choice) async {
    final session = state.session;
    if (session == null || state.answers.containsKey(roundIndex)) return;
    // Optimistic: the button locks in at once.
    state = state.copyWith(
      answers: {...state.answers, roundIndex: choice},
      clearError: true,
    );
    try {
      await client.player.answer(
        session.roomCode,
        session.playerId,
        session.playerToken,
        choice,
      );
    } on ArenaException catch (e) {
      if (e.message.contains('already answered')) return;
      final answers = {...state.answers}..remove(roundIndex);
      state = state.copyWith(answers: answers, error: e.message);
    } catch (_) {
      final answers = {...state.answers}..remove(roundIndex);
      state = state.copyWith(
        answers: answers,
        error: 'That answer did not reach the server. Tap again.',
      );
    }
  }

  /// One tug-of-war tap. Taps are sent in small batches 4 times a second.
  void tap() {
    if (state.session == null) return;
    _unsentTaps++;
    state = state.copyWith(myTaps: state.myTaps + 1);
    _tapFlush ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _flushTaps());
  }

  void resetTaps() {
    _tapFlush?.cancel();
    _tapFlush = null;
    _unsentTaps = 0;
    if (state.myTaps != 0) state = state.copyWith(myTaps: 0);
  }

  void _flushTaps() {
    final session = state.session;
    if (session == null || _unsentTaps == 0) return;
    // The server accepts up to 8 pulls per batch; extra taps are dropped,
    // which also stops auto-clickers.
    final batch = min(_unsentTaps, 8);
    _unsentTaps = 0;
    unawaited(
      client.player
          .tap(session.roomCode, session.playerId, session.playerToken, batch)
          .catchError((Object _) {}),
    );
  }

  Future<void> react(String emoji) async {
    final session = state.session;
    if (session == null) return;
    try {
      await client.player.react(
        session.roomCode,
        session.playerId,
        session.playerToken,
        emoji,
      );
    } catch (_) {
      // Reactions are fire-and-forget.
    }
  }

  void clearError() => state = state.copyWith(clearError: true);

  Future<void> leave() async {
    resetTaps();
    await SessionStore.clearPlayer();
    state = const PlayerState();
  }
}

final playerProvider = NotifierProvider<PlayerController, PlayerState>(
  PlayerController.new,
);
