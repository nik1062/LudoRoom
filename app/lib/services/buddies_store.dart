import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Buddy {
  const Buddy({
    required this.id,
    required this.name,
    this.seat = 0,
    this.addedAt = 0,
  });

  final String id;
  final String name;
  final int seat;
  final int addedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'seat': seat,
        'addedAt': addedAt,
      };

  factory Buddy.fromJson(Map<String, dynamic> json) => Buddy(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? 'Friend'}',
        seat: (json['seat'] as num?)?.toInt() ?? 0,
        addedAt: (json['addedAt'] as num?)?.toInt() ?? 0,
      );
}

class BuddiesStore extends ChangeNotifier {
  BuddiesStore._();
  static final BuddiesStore instance = BuddiesStore._();

  static const String _prefsKey = 'buddies_v1';
  final List<Buddy> _buddies = <Buddy>[];
  bool _loaded = false;

  List<Buddy> get buddies => List<Buddy>.unmodifiable(_buddies);

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final dynamic item in decoded) {
            if (item is Map) {
              final Buddy b = Buddy.fromJson(item.cast<String, dynamic>());
              if (b.name.isNotEmpty) _buddies.add(b);
            }
          }
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode(_buddies.map((Buddy b) => b.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> addBuddy(String name, {int seat = 0}) async {
    await init();
    final String clean = name.trim();
    if (clean.isEmpty) return;
    if (_buddies.any((Buddy b) => b.name.toLowerCase() == clean.toLowerCase())) {
      return;
    }
    _buddies.insert(
      0,
      Buddy(
        id: 'buddy_${DateTime.now().microsecondsSinceEpoch}',
        name: clean,
        seat: seat % 4,
        addedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> removeBuddy(String id) async {
    await init();
    _buddies.removeWhere((Buddy b) => b.id == id);
    await _persist();
    notifyListeners();
  }
}
