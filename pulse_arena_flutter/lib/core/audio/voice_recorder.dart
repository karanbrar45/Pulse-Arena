import 'dart:typed_data';

import 'package:record/record.dart';

import 'recording_io.dart' if (dart.library.js_interop) 'recording_web.dart';

/// Records a short question from the microphone as 16 kHz mono WAV, the
/// format Gnani speech-to-text handles best.
class VoiceRecorder {
  final _recorder = AudioRecorder();

  /// Asks for the microphone only when the host taps the mic button.
  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<void> start() async {
    const config = RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 16000,
      numChannels: 1,
    );
    await _recorder.start(config, path: await recordingPath());
  }

  /// Stops and returns the audio, or null if nothing was recorded.
  Future<Uint8List?> stop() async {
    final result = await _recorder.stop();
    if (result == null || result.isEmpty) return null;
    return readRecording(result);
  }

  Future<void> cancel() => _recorder.cancel();

  Future<void> dispose() => _recorder.dispose();
}
