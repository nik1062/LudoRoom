import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../models/room_state.dart';

typedef SessionListener = void Function(String uid, String? token);

/// Thin Socket.io client for the Ludo Room game server.
///
/// Two connections are opened on purpose:
///   * the game socket (default namespace) carries every authoritative state;
///   * the chat socket (`/chat`) carries messages only, so chat can never queue
///     ahead of a dice roll.
///
/// Both prove their identity with a signed session token from the server
/// (`session:hello`). See SECURITY.md.
class SocketService {
  SocketService({
    required this.url,
    required this.uid,
    required this.name,
    this.token,
    this.onSession,
  });

  final String url;
  final String name;
  final SessionListener? onSession;

  String uid;
  String? token;

  io.Socket? _game;
  io.Socket? _chat;
  bool _connected = false;
  bool _chatConnected = false;
  bool _helloSent = false;
  String? _roomCode;

  final StreamController<RoomState> _states = StreamController<RoomState>.broadcast();
  final StreamController<ChatMessage> _chats = StreamController<ChatMessage>.broadcast();
  final StreamController<bool> _connection = StreamController<bool>.broadcast();
  final StreamController<String> _errors = StreamController<String>.broadcast();

  Stream<RoomState> get states => _states.stream;
  Stream<ChatMessage> get chats => _chats.stream;
  Stream<bool> get connection => _connection.stream;
  Stream<String> get errors => _errors.stream;
  bool get connected => _connected;
  bool get chatConnected => _chatConnected;

  String get _base => url.replaceAll(RegExp(r'/+$'), '');

  io.OptionBuilder _options() => io.OptionBuilder()
      .setTransports(<String>['websocket', 'polling'])
      .disableAutoConnect()
      .enableReconnection()
      .setReconnectionAttempts(12)
      .setReconnectionDelay(700)
      .setReconnectionDelayMax(4000)
      .setAuth(<String, dynamic>{
        'uid': uid,
        'name': name,
        if (token != null) 'token': token,
      });

  /// Connects, proves the session, then opens the chat channel.
  Future<bool> connect({Duration timeout = const Duration(seconds: 25)}) async {
    if (_game != null && _connected) return true;

    final Completer<bool> completer = Completer<bool>();
    void finish(bool value) {
      if (!completer.isCompleted) completer.complete(value);
    }

    try {
      _game?.dispose();
      final io.Socket socket = io.io(_base, _options().build());
      _game = socket;

      socket.onConnect((dynamic _) {
        _connected = true;
        if (!_connection.isClosed) _connection.add(true);
        finish(true);
        if (_helloSent) unawaited(_restoreRoom(socket));
      });
      socket.onDisconnect((dynamic _) {
        _connected = false;
        if (!_connection.isClosed) _connection.add(false);
      });
      socket.onConnectError((dynamic error) {
        _connected = false;
        if (!_connection.isClosed) _connection.add(false);
        if (!_errors.isClosed) _errors.add('Server unreachable: $error');
        finish(false);
      });
      socket.onError((dynamic error) {
        if (!_errors.isClosed) _errors.add('Connection error: $error');
      });

      socket.on('room:update', (dynamic payload) {
        final RoomState? state = _decodeState(payload);
        if (state != null && !_states.isClosed) _states.add(state);
      });
      socket.on('chat:message', _onChatMessage);
      socket.on('server:error', (dynamic payload) {
        final String text = payload is Map ? '${payload['message']}' : '$payload';
        if (!_errors.isClosed) _errors.add(text);
      });

      socket.connect();
      final bool ok = await completer.future.timeout(
        timeout,
        onTimeout: () => false,
      );
      if (!ok) {
        _connected = false;
        return false;
      }

      final bool authed = await _hello(socket);
      if (!authed) {
        _connected = false;
        return false;
      }
      _helloSent = true;
      unawaited(_connectChat());
      return true;
    } catch (error) {
      debugPrint('Socket connect failed: $error');
      finish(false);
      return false;
    }
  }

  /// Proves (or refreshes) the session on [socket].
  Future<bool> _hello(io.Socket socket) async {
    final Map<String, dynamic> reply = await _emitOn(socket, 'session:hello', <String, dynamic>{
      'uid': uid,
      'name': name,
      'token': token,
    });
    if (reply['ok'] != true) {
      if (!_errors.isClosed) {
        _errors.add('${reply['error'] ?? 'Sign-in required.'}');
      }
      return false;
    }
    final String nextUid = '${reply['uid'] ?? uid}'.trim();
    final dynamic nextToken = reply['token'];
    if (nextUid.isNotEmpty && nextUid != uid) uid = nextUid;
    if (nextToken is String && nextToken.isNotEmpty) token = nextToken;
    onSession?.call(uid, token);
    return true;
  }

  /// Re-joins the same room after a drop: same uid, same seat, latest state.
  Future<void> _restoreRoom(io.Socket socket) async {
    await _hello(socket);
    final String? code = _roomCode;
    if (code == null) return;
    final Map<String, dynamic> reply = await _emitOn(socket, 'room:join', <String, dynamic>{
      'code': code,
      'name': name,
    });
    if (reply['ok'] == true) {
      final dynamic state = reply['state'];
      final RoomState? decoded = state is Map ? _decodeState(state) : null;
      if (decoded != null && !_states.isClosed) _states.add(decoded);
    }
    final String? chatCode = _roomCode;
    if (chatCode != null) unawaited(_chatJoin(chatCode));
  }

  Future<void> _connectChat() async {
    try {
      _chat?.dispose();
      final io.Socket chat = io.io('$_base/chat', _options().build());
      _chat = chat;

      chat.onConnect((dynamic _) async {
        _chatConnected = true;
        await _hello(chat);
        final String? code = _roomCode;
        if (code != null) await _chatJoin(code);
      });
      chat.onDisconnect((dynamic _) => _chatConnected = false);
      chat.onConnectError((dynamic _) => _chatConnected = false);
      chat.onError((dynamic _) {});
      chat.on('chat:message', _onChatMessage);

      chat.connect();
    } catch (error) {
      debugPrint('Chat socket failed: $error');
    }
  }

  void _onChatMessage(dynamic payload) {
    final Map<String, dynamic>? map = _asMap(payload);
    if (map == null) return;
    try {
      final ChatMessage message = ChatMessage.fromJson(map);
      if (!_chats.isClosed) _chats.add(message);
    } catch (error) {
      debugPrint('Bad chat message: $error');
    }
  }

  Future<void> _chatJoin(String code) async {
    final io.Socket? chat = _chat;
    if (chat == null || !chat.connected) return;
    final Map<String, dynamic> reply = await _emitOn(chat, 'chat:join', <String, dynamic>{
      'code': code,
    });
    if (reply['ok'] == true) {
      final dynamic state = reply['state'];
      if (state is Map) {
        final dynamic history = state['chat'];
        if (history is List) {
          for (final dynamic raw in history) {
            final Map<String, dynamic>? map = _asMap(raw);
            if (map == null) continue;
            try {
              if (!_chats.isClosed) _chats.add(ChatMessage.fromJson(map));
            } catch (_) {}
          }
        }
      }
    }
  }

  /// Tells the client which room to restore after a network drop.
  void attachRoom(String code) {
    _roomCode = code.toUpperCase();
    unawaited(_chatJoin(_roomCode!));
  }

  void detachRoom() {
    _roomCode = null;
  }

  RoomState? _decodeState(dynamic payload) {
    final Map<String, dynamic>? map = _asMap(payload);
    if (map == null) return null;
    try {
      return RoomState.fromJson(map);
    } catch (error) {
      debugPrint('Bad room state: $error');
      return null;
    }
  }

  Map<String, dynamic>? _asMap(dynamic payload) {
    if (payload is Map<String, dynamic>) return payload;
    if (payload is Map) return payload.cast<String, dynamic>();
    return null;
  }

  Future<Map<String, dynamic>> _emitOn(
    io.Socket socket,
    String event, [
    Map<String, dynamic>? payload,
  ]) async {
    try {
      final dynamic reply = await socket
          .emitWithAckAsync(event, payload ?? <String, dynamic>{})
          .timeout(const Duration(seconds: 10));
      final Map<String, dynamic>? map = _asMap(reply);
      if (map == null) {
        return <String, dynamic>{
          'ok': false,
          'error': 'Unexpected reply from the server.',
        };
      }
      return map;
    } on TimeoutException {
      return <String, dynamic>{
        'ok': false,
        'error': 'The server did not respond in time.',
      };
    } catch (error) {
      return <String, dynamic>{'ok': false, 'error': '$error'};
    }
  }

  Future<Map<String, dynamic>> _emit(
    String event, [
    Map<String, dynamic>? payload,
  ]) async {
    final io.Socket? socket = _game;
    if (socket == null || !socket.connected) {
      return <String, dynamic>{
        'ok': false,
        'error': 'Not connected to the game server.',
      };
    }
    return _emitOn(socket, event, payload);
  }

  Future<Map<String, dynamic>> createRoom({required int playerCount}) =>
      _emit('room:create', <String, dynamic>{
        'name': name,
        'playerCount': playerCount,
      });

  Future<Map<String, dynamic>> joinRoom(String code) => _emit(
        'room:join',
        <String, dynamic>{'code': code.toUpperCase(), 'name': name},
      );

  Future<Map<String, dynamic>> toggleReady() => _emit('room:ready');

  Future<Map<String, dynamic>> startGame() => _emit('room:start');

  Future<Map<String, dynamic>> addBot() => _emit('room:add-bot');

  Future<Map<String, dynamic>> selectSeat(int seat) =>
      _emit('room:select-seat', <String, dynamic>{'seat': seat});

  Future<Map<String, dynamic>> rollDice([String? rollId]) => _emit(
        'game:roll',
        <String, dynamic>{'rollId': ?rollId},
      );

  Future<Map<String, dynamic>> moveToken(int tokenIndex, {String? moveId}) =>
      _emit('game:move', <String, dynamic>{
        'token': tokenIndex,
        'moveId': ?moveId,
      });

  /// Sends on the chat channel and falls back to the game socket only when the
  /// dedicated connection is unavailable.
  Future<Map<String, dynamic>> sendChat(String text, {String type = 'text'}) async {
    final Map<String, dynamic> payload = <String, dynamic>{'text': text, 'type': type};
    final io.Socket? chat = _chat;
    if (chat != null && chat.connected) {
      return _emitOn(chat, 'chat:send', payload);
    }
    return _emit('chat:send', payload);
  }

  Future<Map<String, dynamic>> rematch() => _emit('game:rematch');

  Future<Map<String, dynamic>> requestState() => _emit('room:state');

  Future<void> leave() async {
    await _emit('room:leave');
    detachRoom();
    await disconnect();
  }

  Future<void> disconnect() async {
    _connected = false;
    _chatConnected = false;
    _helloSent = false;
    try {
      _chat?.dispose();
    } catch (_) {}
    _chat = null;
    try {
      _game?.dispose();
    } catch (_) {}
    _game = null;
    if (!_connection.isClosed) _connection.add(false);
  }

  Future<void> dispose() async {
    await disconnect();
    await _states.close();
    await _chats.close();
    await _connection.close();
    await _errors.close();
  }
}
