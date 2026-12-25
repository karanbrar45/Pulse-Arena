import 'dart:convert';

import 'package:pulse_arena_client/pulse_arena_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the player's or host's session on this device, so a refresh
/// or a dropped connection puts them straight back in the room.
abstract final class SessionStore {
  static const _playerKey = 'pulse_arena.player';
  static const _hostKey = 'pulse_arena.host';

  static Future<void> savePlayer(PlayerSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playerKey, jsonEncode(session.toJson()));
  }

  static Future<PlayerSession?> loadPlayer() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playerKey);
    if (raw == null) return null;
    try {
      return PlayerSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await prefs.remove(_playerKey);
      return null;
    }
  }

  static Future<void> clearPlayer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_playerKey);
  }

  static Future<void> saveHost(HostSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_hostKey, jsonEncode(session.toJson()));
  }

  static Future<HostSession?> loadHost() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_hostKey);
    if (raw == null) return null;
    try {
      return HostSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await prefs.remove(_hostKey);
      return null;
    }
  }

  static Future<void> clearHost() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hostKey);
  }
}
