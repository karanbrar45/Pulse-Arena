import 'package:serverpod/serverpod.dart';

import '../arena/arena_hub.dart';
import '../arena/decks.dart';
import '../generated/protocol.dart';

/// Everything the host can do from the stage (the big screen). Every method except room
/// creation checks the host token on the server.
class StageEndpoint extends Endpoint {
  ArenaHub get _hub => ArenaHub.instance;

  /// Creates a room with the host's own deck (may be empty: rounds can be
  /// added later, also by voice).
  Future<HostSession> createRoom(
    Session session,
    String title,
    String language,
    List<RoundDraft> rounds,
  ) {
    return _hub.createRoom(
      session,
      title: title,
      language: language,
      drafts: rounds,
    );
  }

  /// Creates a room with a ready-made deck: `demo` or `classroom`.
  Future<HostSession> createRoomFromDeck(
    Session session,
    String deck,
    String language,
  ) {
    return _hub.createRoom(
      session,
      title: deck == 'classroom' ? 'Class Check-in' : 'PulseArena Live',
      language: language,
      drafts: Decks.byName(deck),
    );
  }

  /// True if [hostToken] runs room [code]. Lets the host screen survive a
  /// page refresh.
  Future<bool> verify(Session session, String code, String hostToken) async {
    try {
      await _hub.requireHost(session, code, hostToken);
      return true;
    } on ArenaException {
      return false;
    }
  }

  /// Adds a round. With [playNext] it is played right after the current one.
  /// Returns the new number of rounds.
  Future<int> addRound(
    Session session,
    String code,
    String hostToken,
    RoundDraft round,
    bool playNext,
  ) {
    return _hub.addRound(session, code, hostToken, round, playNext: playNext);
  }

  /// Moves the room one step forward.
  Future<void> advance(Session session, String code, String hostToken) =>
      _hub.advance(session, code, hostToken);

  /// Jumps to the final podium.
  Future<void> endGame(Session session, String code, String hostToken) =>
      _hub.endGame(session, code, hostToken);

  /// Deletes the room and all its data now.
  Future<void> closeRoom(Session session, String code, String hostToken) =>
      _hub.closeRoom(session, code, hostToken);

  /// Removes a player (for an inappropriate nickname, for example).
  Future<void> kick(
    Session session,
    String code,
    String hostToken,
    int playerId,
  ) =>
      _hub.kick(session, code, hostToken, playerId);
}
