import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

import '../arena/arena_hub.dart';
import '../arena/gnani_client.dart';
import '../arena/rules.dart';
import '../arena/voice_parser.dart';
import '../generated/protocol.dart';

/// Voice features powered by Gnani (Indian-language speech AI).
///
/// The Gnani key is read from Serverpod passwords as `gnaniApiKey`:
/// locally from config/passwords.yaml, on Serverpod Cloud from
/// `serverpod cloud password set gnaniApiKey`. It never reaches the app.
class VoiceEndpoint extends Endpoint {
  ArenaHub get _hub => ArenaHub.instance;

  /// True if voice is set up on this server. The app hides the mic if not.
  Future<bool> isEnabled(Session session) async {
    final key = session.passwords['gnaniApiKey'];
    return key != null && key.isNotEmpty;
  }

  /// Host speaks a question, Gnani transcribes it, and the server turns it
  /// into a round the host can check and add.
  Future<VoiceDraft> draftRound(
    Session session,
    String code,
    String hostToken,
    ByteData audio,
    String fileName,
  ) async {
    await _hub.requireHost(session, code, hostToken);
    final gnani = _client(session);
    if (!_hub.allowVoiceCall(code)) {
      throw ArenaException(message: 'One moment, still working on the last one.');
    }

    final bytes = audio.buffer.asUint8List(audio.offsetInBytes, audio.lengthInBytes);
    if (bytes.length < 2000) {
      throw ArenaException(message: 'That recording was too short. Try again.');
    }
    if (bytes.length > Rules.maxVoiceBytes) {
      throw ArenaException(message: 'Keep the recording under 9 seconds.');
    }

    final safeName = RegExp(r'^[\w.-]{1,40}$').hasMatch(fileName)
        ? fileName
        : 'question.wav';

    try {
      final result = await gnani.transcribe(bytes, fileName: safeName);
      if (result.transcript.isEmpty) {
        throw ArenaException(
          message: 'I could not hear a question. Try again closer to the mic.',
        );
      }
      session.log('Gnani STT (${result.languageCode}): ${result.transcript}');
      return VoiceParser.parse(result.transcript, result.languageCode);
    } on GnaniException catch (e) {
      session.log('Gnani STT failed: $e', level: LogLevel.warning);
      throw ArenaException(
        message: 'The voice service said no (${e.statusCode}). '
            'Try again or type the question.',
      );
    } on TimeoutException {
      throw ArenaException(message: 'The voice service is slow right now. Try again.');
    } on SocketException {
      throw ArenaException(message: 'Could not reach the voice service.');
    }
  }

  /// Reads [text] aloud in the room's language. Returns WAV audio.
  Future<ByteData> speak(
    Session session,
    String code,
    String hostToken,
    String text,
  ) async {
    final room = await _hub.requireHost(session, code, hostToken);
    final gnani = _client(session);
    final clean = Rules.cleanText(text, maxLength: Rules.maxSpeakLength);
    if (clean.isEmpty) {
      throw ArenaException(message: 'Nothing to read out.');
    }

    final key = '${room.language}|$clean';
    final cached = _hub.cachedSpeech(room.code, key);
    if (cached != null) return _toByteData(cached);

    try {
      final audio = await gnani.synthesize(clean, language: room.language);
      _hub.cacheSpeech(room.code, key, audio);
      return _toByteData(audio);
    } on GnaniException catch (e) {
      session.log('Gnani TTS failed: $e', level: LogLevel.warning);
      throw ArenaException(message: 'Could not read this out (${e.statusCode}).');
    } on TimeoutException {
      throw ArenaException(message: 'The voice service is slow right now.');
    } on SocketException {
      throw ArenaException(message: 'Could not reach the voice service.');
    }
  }

  GnaniClient _client(Session session) {
    final key = session.passwords['gnaniApiKey'];
    if (key == null || key.isEmpty) {
      throw ArenaException(
        message: 'Voice is not set up on this server. Add the gnaniApiKey password.',
      );
    }
    return GnaniClient(key);
  }

  static ByteData _toByteData(List<int> bytes) {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    return ByteData.view(data.buffer, data.offsetInBytes, data.lengthInBytes);
  }
}
