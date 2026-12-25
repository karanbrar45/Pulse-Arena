import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pulse_arena_client/pulse_arena_client.dart';

import '../core/client.dart';
import '../core/session_store.dart';

class HostState {
  const HostState({
    this.session,
    this.busy = false,
    this.error,
    this.voiceEnabled = false,
    this.narrate = true,
  });

  final HostSession? session;
  final bool busy;
  final String? error;
  final bool voiceEnabled;
  final bool narrate;

  HostState copyWith({
    HostSession? session,
    bool clearSession = false,
    bool? busy,
    String? error,
    bool clearError = false,
    bool? voiceEnabled,
    bool? narrate,
  }) {
    return HostState(
      session: clearSession ? null : (session ?? this.session),
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      narrate: narrate ?? this.narrate,
    );
  }
}

/// The host's side: creating the room and driving it. Every call is checked
/// on the server with the host token.
class HostController extends Notifier<HostState> {
  @override
  HostState build() => const HostState();

  HostSession get _session {
    final session = state.session;
    if (session == null) throw StateError('No room yet');
    return session;
  }

  /// Returns the saved room, if the server still knows this host.
  Future<HostSession?> restore() async {
    final saved = await SessionStore.loadHost();
    if (saved == null) return null;
    try {
      final ok = await client.stage.verify(saved.roomCode, saved.hostToken);
      if (!ok) {
        await SessionStore.clearHost();
        return null;
      }
      await _adopt(saved);
      return saved;
    } catch (_) {
      return null;
    }
  }

  Future<bool> createFromDeck(String deck, String language) => _run(() async {
        final session = await client.stage.createRoomFromDeck(deck, language);
        await _adopt(session);
      });

  Future<bool> createCustom(
    String title,
    String language,
    List<RoundDraft> rounds,
  ) =>
      _run(() async {
        final session = await client.stage.createRoom(title, language, rounds);
        await _adopt(session);
      });

  Future<void> _adopt(HostSession session) async {
    await SessionStore.saveHost(session);
    var voice = false;
    try {
      voice = await client.voice.isEnabled();
    } catch (_) {
      voice = false;
    }
    state = state.copyWith(session: session, voiceEnabled: voice, clearError: true);
  }

  Future<bool> advance() => _run(
        () => client.stage.advance(_session.roomCode, _session.hostToken),
        showBusy: false,
      );

  Future<bool> endGame() =>
      _run(() => client.stage.endGame(_session.roomCode, _session.hostToken));

  Future<bool> closeRoom() => _run(() async {
        await client.stage.closeRoom(_session.roomCode, _session.hostToken);
        await SessionStore.clearHost();
        state = state.copyWith(clearSession: true);
      });

  Future<bool> kick(int playerId) => _run(
        () => client.stage.kick(_session.roomCode, _session.hostToken, playerId),
        showBusy: false,
      );

  Future<bool> addRound(RoundDraft round, {required bool playNext}) => _run(
        () => client.stage.addRound(
          _session.roomCode,
          _session.hostToken,
          round,
          playNext,
        ),
      );

  /// Sends a recording to Gnani (through the server) and returns a draft.
  Future<VoiceDraft?> draftFromVoice(Uint8List wav) async {
    VoiceDraft? draft;
    final ok = await _run(() async {
      draft = await client.voice.draftRound(
        _session.roomCode,
        _session.hostToken,
        ByteData.sublistView(wav),
        'question.wav',
      );
    });
    return ok ? draft : null;
  }

  /// Narration audio for [text] in the room's language.
  Future<Uint8List?> speak(String text) async {
    final session = state.session;
    if (session == null || !state.voiceEnabled || !state.narrate) return null;
    try {
      final data = await client.voice.speak(session.roomCode, session.hostToken, text);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      // Narration is a bonus; the game goes on without it.
      return null;
    }
  }

  void toggleNarrate() => state = state.copyWith(narrate: !state.narrate);

  void clearError() => state = state.copyWith(clearError: true);

  Future<void> forget() async {
    await SessionStore.clearHost();
    state = const HostState();
  }

  /// One host action at a time, so a double tap on "Next" can never skip
  /// a phase.
  bool _inFlight = false;

  Future<bool> _run(Future<void> Function() action, {bool showBusy = true}) async {
    if (_inFlight) return false;
    _inFlight = true;
    state = state.copyWith(busy: showBusy, clearError: true);
    try {
      await action();
      state = state.copyWith(busy: false);
      return true;
    } on ArenaException catch (e) {
      state = state.copyWith(busy: false, error: e.message);
    } catch (e) {
      state = state.copyWith(
        busy: false,
        error: 'Could not reach the server. Check the connection and try again.',
      );
    } finally {
      _inFlight = false;
    }
    return false;
  }
}

final hostProvider = NotifierProvider<HostController, HostState>(
  HostController.new,
);
