import 'package:flutter/foundation.dart';

import 'client.dart';

/// The join link encoded in the QR code. Opening it on any phone loads the
/// web app with the code filled in: no install needed.
String joinLink(String code) {
  if (kIsWeb) {
    final base = Uri.base;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: base.path.isEmpty ? '/' : base.path,
      queryParameters: {'code': code},
    ).toString();
  }
  final api = Uri.parse(apiUrl);
  // https://myproject.api.serverpod.space/ serves its web app at
  // https://myproject.serverpod.space/
  if (api.host.endsWith('.api.serverpod.space')) {
    final host = api.host.replaceFirst('.api.serverpod.space', '.serverpod.space');
    return Uri(scheme: 'https', host: host, path: '/', queryParameters: {'code': code})
        .toString();
  }
  // Local development: the web server runs on port 8082.
  return Uri(
    scheme: api.scheme,
    host: api.host,
    port: 8082,
    path: '/',
    queryParameters: {'code': code},
  ).toString();
}

/// A short address to read out next to the QR code.
String shortJoinAddress(String code) {
  final uri = Uri.parse(joinLink(code));
  final port = uri.hasPort && uri.port != 80 && uri.port != 443 ? ':${uri.port}' : '';
  return '${uri.host}$port';
}

/// The code from a scanned QR link (?code=ABCD), if the web app was opened
/// that way.
String? codeFromLaunchUrl() {
  if (!kIsWeb) return null;
  final code = Uri.base.queryParameters['code'];
  if (code == null || code.trim().isEmpty) return null;
  return code.trim().toUpperCase();
}
