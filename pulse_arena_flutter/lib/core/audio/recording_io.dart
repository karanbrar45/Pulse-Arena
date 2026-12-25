import 'dart:io';
import 'dart:typed_data';

/// Where to record on Android, iOS and desktop.
Future<String> recordingPath() async =>
    '${Directory.systemTemp.path}/pulse_question_${DateTime.now().millisecondsSinceEpoch}.wav';

/// Reads the finished recording and deletes the temp file.
Future<Uint8List> readRecording(String path) async {
  final file = File(path);
  final bytes = await file.readAsBytes();
  try {
    await file.delete();
  } catch (_) {
    // A leftover temp file is harmless.
  }
  return bytes;
}
