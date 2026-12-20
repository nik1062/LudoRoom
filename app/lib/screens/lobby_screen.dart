import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/screens/game_screen.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  final GameController _controller = GameController.instance;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final RoomState? room = _controller.room;
    if (room != null && room.isPlaying) {
      return const GameScreen();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Room Lobby'),
        actions: <Widget>[
          if (room != null)
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              tooltip: 'Leave Room',
              onPressed: () async {
                await _controller.leaveRoom();
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
      body: room == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.meeting_room_outlined,
                      size: 56,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No active room',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    AppButton(
                      label: 'Back',
                      expand: false,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: <Color>[
                            AppColors.primary,
                            AppColors.primaryDark,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Text(
                                  'ROOM CODE',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  room.code,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton.filledTonal(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: room.code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Room code copied!'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded),
                            tooltip: 'Copy code',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Players (${room.players.length}/4)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    ...room.players.map((RoomPlayer player) {
                      final bool isHostSeat = player.uid == room.hostId;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            leading: AvatarCircle(
                              name: player.name,
                              seat: player.seat,
                              showBadge: player.bot,
                            ),
                            title: Text(
                              player.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            subtitle: Text(
                              isHostSeat
                                  ? 'Host • ${AppColors.seatNames[player.seat % 4]}'
                                  : (player.bot
                                      ? 'AI Bot • ${AppColors.seatNames[player.seat % 4]}'
                                      : AppColors.seatNames[player.seat % 4]),
                            ),
                            trailing: Chip(
                              label: Text(
                                player.ready ? 'Ready' : 'Waiting',
                                style: TextStyle(
                                  color: player.ready
                                      ? AppColors.success
                                      : AppColors.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                    if (_controller.isHost &&
                        room.players.length < 4) ...<Widget>[
                      AppButton(
                        label: 'Add Bot',
                        icon: Icons.smart_toy_outlined,
                        variant: AppButtonVariant.secondary,
                        onPressed: _controller.addBot,
                      ),
                      const SizedBox(height: 10),
                    ],
                    AppButton(
                      label: _controller.iAmReady ? 'Not Ready' : 'Ready Up',
                      icon: _controller.iAmReady
                          ? Icons.close_rounded
                          : Icons.check_circle_outline_rounded,
                      variant: _controller.iAmReady
                          ? AppButtonVariant.ghost
                          : AppButtonVariant.secondary,
                      onPressed: _controller.toggleReady,
                    ),
                    if (_controller.isHost) ...<Widget>[
                      const SizedBox(height: 10),
                      AppButton(
                        label: 'Start Game',
                        icon: Icons.play_arrow_rounded,
                        onPressed:
                            _controller.canStart ? _controller.startGame : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
