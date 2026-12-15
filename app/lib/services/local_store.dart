import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Thin, typed wrapper over [SharedPreferences].
///
/// Used for the offline profile, settings, local stats and the local
/// leaderboard. Every call is fault tolerant: a broken store must never stop
/// the app from starting.
class LocalStore {
  LocalStore._(this._prefs);

  final SharedPreferences _prefs;

  static Future<LocalStore> open() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return LocalStore._(prefs);
  }

  String? getString(String key) {
    try {
      return _prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> setString(String key, String value) async {
    try {
      await _prefs.setString(key, value);
    } catch (_) {}
  }

  bool getBool(String key, {bool fallback = false}) {
    try {
      return _prefs.getBool(key) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> setBool(String key, bool value) async {
    try {
      await _prefs.setBool(key, value);
    } catch (_) {}
  }

  int getInt(String key, {int fallback = 0}) {
    try {
      return _prefs.getInt(key) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> setInt(String key, int value) async {
    try {
      await _prefs.setInt(key, value);
    } catch (_) {}
  }

  Map<String, dynamic> getMap(String key) {
    final String? raw = getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> setMap(String key, Map<String, dynamic> value) async {
    try {
      await setString(key, jsonEncode(value));
    } catch (_) {}
  }

  List<Map<String, dynamic>> getList(String key) {
    final String? raw = getString(key);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) => e.cast<String, dynamic>())
            .toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  Future<void> setList(String key, List<Map<String, dynamic>> value) async {
    try {
      await setString(key, jsonEncode(value));
    } catch (_) {}
  }

  Future<void> remove(String key) async {
    try {
      await _prefs.remove(key);
    } catch (_) {}
  }
}
