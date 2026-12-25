import 'package:serverpod/serverpod.dart';

import '../arena/arena_hub.dart';
import '../generated/protocol.dart';

/// The live side of a room, for the host screen and every phone.
class ArenaEndpoint extends Endpoint {
  ArenaHub get _hub => ArenaHub.instance;

  /// The current state of a room. Also used to check a join code.
  Future<RoomSnapshot> snapshot(Session session, String code) =>
      _hub.buildSnapshot(session, code);

  /// Live events for a room. The first event is always a full snapshot, so a
  /// late joiner or a reconnecting phone sees the current state at once.
  ///
  /// Phones pass their player id and token so the host can see who is
  /// online. The host screen and spectators pass nulls.
  Stream<ArenaEvent> watch(
    Session session,
    String code,
    int? playerId,
    String? playerToken,
  ) async* {
    final room = await _hub.requireRoom(session, code);

    // Listen before building the snapshot, so no event can fall in between.
    final events = session.messages.createStream<ArenaEvent>(
      ArenaHub.channelFor(room.code),
    );

    if (playerId != null && playerToken != null) {
      final online = await _hub.markOnline(
        session,
        room.code,
        playerId,
        playerToken,
      );
      if (online) {
        session.addWillCloseListener((_) {
          _hub.markOffline(room.code, playerId);
        });
      }
    }

    yield ArenaEvent(
      type: ArenaEventType.snapshot,
      snapshot: await _hub.buildSnapshot(session, room.code),
    );
    yield* events;
  }
}
