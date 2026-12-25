import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Plays the narration WAV that the server gets from Gnani text-to-speech.
class SpeechPlayer {
  final _player = AudioPlayer();

  Future<void> play(Uint8List wav) async {
    await _player.stop();
    if (kIsWeb) {
      // Browsers play a data: URL directly.
      await _player.play(UrlSource('data:audio/wav;base64,${base64Encode(wav)}'));
    } else {
      await _player.play(BytesSource(wav));
    }
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() => _player.dispose();
}
