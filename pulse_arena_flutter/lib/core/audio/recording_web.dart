import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// On the web the recorder ignores the path and returns a blob: URL.
Future<String> recordingPath() async => '';

/// Fetches the recording from the blob: URL the browser recorder returned.
Future<Uint8List> readRecording(String blobUrl) async {
  final response = await http.get(Uri.parse(blobUrl));
  return response.bodyBytes;
}
