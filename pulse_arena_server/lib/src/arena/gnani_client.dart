import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Uint8List;

/// An error answer from the Gnani API.
class GnaniException implements Exception {
  GnaniException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'GnaniException($statusCode): $message';
}

/// Minimal client for Gnani's Speech APIs (docs.gnani.ai).
///
/// Runs only on the server: the API key comes from Serverpod passwords
/// (`gnaniApiKey`) and never reaches the app.
class GnaniClient {
  GnaniClient(this.apiKey);

  final String apiKey;

  static const _sttUrl = 'https://api.vachana.ai/stt/v3';
  static const _ttsUrl = 'https://api.vachana.ai/api/v1/tts/inference';
  static const sttModel = 'prisma-v3.0';
  static const ttsModel = 'timbre-v3.0';

  /// Speaks all ten supported languages on Timbre v3.0.
  static const ttsVoice = 'Shivani';

  static const _timeout = Duration(seconds: 30);

  /// Speech to text. [languageCode] `indic-auto` lets Gnani detect the
  /// language (English, Hindi, Punjabi and more, including code-mixing).
  Future<({String transcript, String? languageCode})> transcribe(
    Uint8List audio, {
    required String fileName,
    String languageCode = 'indic-auto',
  }) async {
    final boundary = 'pulsearena${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);

    void field(String name, String value) {
      body.add(utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$name"\r\n\r\n'
        '$value\r\n',
      ));
    }

    field('model', sttModel);
    field('language_code', languageCode);
    body.add(utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="audio_file"; filename="$fileName"\r\n'
      'Content-Type: ${_mimeType(fileName)}\r\n\r\n',
    ));
    body.add(audio);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));

    final response = await _post(
      _sttUrl,
      contentType: 'multipart/form-data; boundary=$boundary',
      body: body.takeBytes(),
    );
    final text = utf8.decode(response.bytes, allowMalformed: true);
    if (response.statusCode != 200) {
      throw GnaniException(response.statusCode, _errorMessage(text));
    }
    final json = jsonDecode(text) as Map<String, dynamic>;
    return (
      transcript: (json['transcript'] as String? ?? '').trim(),
      languageCode: json['detected_language_code'] as String?,
    );
  }

  /// Text to speech. Returns WAV audio.
  Future<Uint8List> synthesize(String text, {required String language}) async {
    final payload = jsonEncode({
      'text': text,
      'voice': ttsVoice,
      'model': ttsModel,
      'language': language,
      'audio_config': {
        'sample_rate': 22050,
        'encoding': 'linear_pcm',
        'container': 'wav',
      },
    });
    final response = await _post(
      _ttsUrl,
      contentType: 'application/json',
      body: utf8.encode(payload),
    );
    if (response.statusCode != 200) {
      final message = utf8.decode(response.bytes, allowMalformed: true);
      throw GnaniException(response.statusCode, _errorMessage(message));
    }
    return response.bytes;
  }

  Future<({int statusCode, Uint8List bytes})> _post(
    String url, {
    required String contentType,
    required List<int> body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(Uri.parse(url)).timeout(_timeout);
      request.headers.set('X-API-Key-ID', apiKey);
      request.headers.set(HttpHeaders.contentTypeHeader, contentType);
      request.contentLength = body.length;
      request.add(body);
      final response = await request.close().timeout(_timeout);
      final collected = await response
          .fold<BytesBuilder>(BytesBuilder(copy: false), (b, chunk) => b..add(chunk))
          .timeout(_timeout);
      return (statusCode: response.statusCode, bytes: collected.takeBytes());
    } finally {
      client.close(force: true);
    }
  }

  static String _mimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.ogg') || lower.endsWith('.opus')) return 'audio/ogg';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.webm')) return 'audio/webm';
    return 'application/octet-stream';
  }

  static String _errorMessage(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map && json['message'] is String) return json['message'] as String;
      if (json is Map && json['detail'] != null) return '${json['detail']}';
    } catch (_) {
      // Not JSON; fall through.
    }
    return body.length > 200 ? body.substring(0, 200) : body;
  }
}
