import 'package:pulse_arena_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  // The game engine uses its own transactions and background timers, so these
  // tests run against a real (test) database and clean up by closing rooms.
  withServerpod(
    'Given a PulseArena room',
    rollbackDatabase: RollbackDatabase.disabled,
    (sessionBuilder, endpoints) {
      late HostSession host;

      setUp(() async {
        host = await endpoints.stage.createRoomFromDeck(sessionBuilder, 'demo', 'en-IN');
      });

      tearDown(() async {
        try {
          await endpoints.stage.closeRoom(sessionBuilder, host.roomCode, host.hostToken);
        } on ArenaException {
          // Already closed by the test.
        }
      });

      test('players join with balanced teams and unique nicknames', () async {
        final a = await endpoints.player.join(sessionBuilder, host.roomCode, 'Asha', '🦁');
        final b = await endpoints.player.join(sessionBuilder, host.roomCode, 'Bilal', '🐯');
        expect(a.team, isNot(b.team));
        await expectLater(
          () => endpoints.player.join(sessionBuilder, host.roomCode, 'asha', '🦊'),
          throwsA(isA<ArenaException>()),
        );
      });

      test('only the host can advance the room', () async {
        await expectLater(
          () => endpoints.stage.advance(sessionBuilder, host.roomCode, 'not-the-token'),
          throwsA(isA<ArenaException>()),
        );
      });

      test('a poll closes when everyone has voted, and scores 100 each', () async {
        final a = await endpoints.player.join(sessionBuilder, host.roomCode, 'Asha', '🦁');
        final b = await endpoints.player.join(sessionBuilder, host.roomCode, 'Bilal', '🐯');

        await endpoints.stage.advance(sessionBuilder, host.roomCode, host.hostToken);
        var snap = await endpoints.arena.snapshot(sessionBuilder, host.roomCode);
        expect(snap.phase, RoomPhase.question);
        expect(snap.round?.kind, RoundKind.poll);

        await endpoints.player.answer(sessionBuilder, host.roomCode, a.playerId, a.playerToken, 0);
        await endpoints.player.answer(sessionBuilder, host.roomCode, b.playerId, b.playerToken, 1);

        snap = await endpoints.arena.snapshot(sessionBuilder, host.roomCode);
        expect(snap.phase, RoomPhase.reveal);
        expect(snap.round?.counts, [1, 1, 0, 0]);
        expect(snap.players.every((p) => p.score == 100), isTrue);
      });

      test('a quiz hides the answer until the reveal and rewards the right one', () async {
        final a = await endpoints.player.join(sessionBuilder, host.roomCode, 'Asha', '🦁');
        final b = await endpoints.player.join(sessionBuilder, host.roomCode, 'Bilal', '🐯');

        // Round 1 (poll): open, then reveal with no answers, then go on.
        await endpoints.stage.advance(sessionBuilder, host.roomCode, host.hostToken);
        await endpoints.stage.advance(sessionBuilder, host.roomCode, host.hostToken);
        await endpoints.stage.advance(sessionBuilder, host.roomCode, host.hostToken);

        var snap = await endpoints.arena.snapshot(sessionBuilder, host.roomCode);
        expect(snap.phase, RoomPhase.question);
        expect(snap.round?.kind, RoundKind.quiz);
        expect(snap.round?.correctIndex, isNull, reason: 'phones must not see the answer');
        expect(snap.round?.counts, isNull, reason: 'live counts would leak the answer');

        // Serverpod is Dart: option 1.
        await endpoints.player.answer(sessionBuilder, host.roomCode, a.playerId, a.playerToken, 1);
        await expectLater(
          () => endpoints.player.answer(sessionBuilder, host.roomCode, a.playerId, a.playerToken, 2),
          throwsA(isA<ArenaException>()),
          reason: 'one answer per player',
        );
        await endpoints.player.answer(sessionBuilder, host.roomCode, b.playerId, b.playerToken, 0);

        snap = await endpoints.arena.snapshot(sessionBuilder, host.roomCode);
        expect(snap.phase, RoomPhase.reveal);
        expect(snap.round?.correctIndex, 1);
        final asha = snap.players.firstWhere((p) => p.id == a.playerId);
        final bilal = snap.players.firstWhere((p) => p.id == b.playerId);
        expect(asha.lastPoints, greaterThanOrEqualTo(500));
        expect(asha.streak, 1);
        expect(bilal.lastPoints, 0);
        expect(snap.players.first.id, a.playerId, reason: 'sorted by score');
      });

      test('a round added with playNext is played next', () async {
        await endpoints.stage.addRound(
          sessionBuilder,
          host.roomCode,
          host.hostToken,
          RoundDraft(
            kind: RoundKind.quiz,
            prompt: 'Spoken question?',
            options: ['Yes', 'No'],
            correctIndex: 0,
            timeLimitSeconds: 10,
          ),
          true,
        );
        await endpoints.stage.advance(sessionBuilder, host.roomCode, host.hostToken);
        final snap = await endpoints.arena.snapshot(sessionBuilder, host.roomCode);
        expect(snap.round?.prompt, 'Spoken question?');
        expect(snap.roundCount, 8);
      });

      test('the live stream starts with a snapshot', () async {
        final first = await endpoints.arena
            .watch(sessionBuilder, host.roomCode, null, null)
            .first;
        expect(first.type, ArenaEventType.snapshot);
        expect(first.snapshot?.code, host.roomCode);
      });

      test('closing a room deletes it', () async {
        await endpoints.stage.closeRoom(sessionBuilder, host.roomCode, host.hostToken);
        await expectLater(
          () => endpoints.arena.snapshot(sessionBuilder, host.roomCode),
          throwsA(isA<ArenaException>()),
        );
      });
    },
  );
}
