import 'package:flutter/foundation.dart';

import '../models/room_state.dart';

/// Chat inbox, deliberately separate from the game state.
///
/// The board listens to `GameController`; chat listens to this store. That is
/// what keeps a message from rebuilding the 15x15 board, and why a chat flood
/// cannot make the dice stutter.
class ChatStore extends ChangeNotifier {
  final List<ChatMessage> _messages = <ChatMessage>[];
  final Set<String> _seen = <String>{};

  List<ChatMessage> get messages => List<ChatMessage>.unmodifiable(_messages);
  int get length => _messages.length;
  bool get isEmpty => _messages.isEmpty;
  ChatMessage? get last => _messages.isEmpty ? null : _messages.last;

  static String _keyOf(ChatMessage message) =>
      '${message.uid}|${message.ts}|${message.text}';

  /// Adds one message. Returns false when it was already in the inbox
  /// (a reconnect snapshot can repeat recent history).
  bool add(ChatMessage message) {
    if (!_addSilently(message)) return false;
    notifyListeners();
    return true;
  }

  bool _addSilently(ChatMessage message) {
    if (!_seen.add(_keyOf(message))) return false;
    _messages.add(message);
    if (_messages.length > 200) {
      final ChatMessage dropped = _messages.removeAt(0);
      _seen.remove(_keyOf(dropped));
    }
    return true;
  }

  /// Merges a server-provided history snapshot without duplicating messages.
  void mergeAll(Iterable<ChatMessage> items) {
    bool changed = false;
    for (final ChatMessage message in items) {
      changed = _addSilently(message) || changed;
    }
    if (changed) notifyListeners();
  }

  void clear() {
    if (_messages.isEmpty && _seen.isEmpty) return;
    _messages.clear();
    _seen.clear();
    notifyListeners();
  }
}
