import 'package:flutter/material.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/screens/game_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _playOffline = true;
  final GameController _controller = GameController.instance;
  bool _justCreatedRoom = false;

  @override
  void initState() {
    super.initState();
    // Check if we already have a game room
    _checkRoomState();
  }

  void _checkRoomState() {
    final controller = GameController.instance;
    if (controller.room != null && controller.room!.isPlaying) {
      setState(() => _playOffline = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ludo Room')),
      body: Center(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    // If already in a game, show GameScreen
    if (_playOffline == false && _justCreatedRoom) {
      return GameScreen();
    }

    // Check room state each time we build
    if (GameController.instance.room != null &&
        GameController.instance.room!.isPlaying) {
      return GameScreen();
    }

    // Build based on _playOffline state
    if (_playOffline) {
      return _buildWaiting();
    }
    return _buildTwoPlayer();
  }

  Widget _buildWaiting() {
    return ElevatedButton(
      onPressed: () {
        setState(() => _playOffline = false);
      },
      child: const Text('Play offline'),
    );
  }

  Widget _buildTwoPlayer() {
    return FilledButton(
      onPressed: () {
        // Trigger room creation and mark that we just created a room
        _controller.createRoom(players: 2, online: false);
        _controller.startGame();
        // Use addPostFrameCallback to ensure the room is set up
        // before the widget tree rebuilds
        WidgetsBinding.instance.addPostFrameCallback((_) {
          setState(() => _justCreatedRoom = true);
        });
      },
      child: const Text('2 players (you vs bot)'),
    );
  }
}