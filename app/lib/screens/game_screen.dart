import 'package:flutter/material.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/screens/chat_screen.dart';
import 'package:ludo_room/screens/game_over_screen.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/dice_widget.dart';
import 'package:ludo_room/widgets/ludo_board.dart';
import 'package:ludo_room/widgets/player_pill.dart';

/// Main game screen — board, player turn header, dice, and slide-over chat.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final GameController _controller = GameController.instance;
  bool _isChatOpen = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _rollDice() => _controller.roll();

  void _openChat() => setState(() => _isChatOpen = true);

  void _closeChat() {
    _controller.pendingChat.value = 0;
    setState(() => _isChatOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final RoomState? room = _controller.room;
    if (room != null && room.isFinished) {
      return const GameOverScreen();
    }

    final bool isMyTurn = room != null && _controller.isMyTurn;
    final RoomPlayer? activePlayer = room?.turnPlayer;

    return Scaffold(
      appBar: AppBar(
        title: Text(room != null ? 'Room ${room.code}' : 'Ludo Room'),
        leading: room != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Leave Match',
                onPressed: () async {
                  await _controller.leaveRoom();
                  if (context.mounted) Navigator.of(context).maybePop();
                },
              )
            : null,
        actions: <Widget>[
          ValueListenableBuilder<int>(
            valueListenable: _controller.pendingChat,
            builder: (BuildContext context, int unread, Widget? _) {
              return IconButton(
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.chat_bubble_outline),
                ),
                tooltip: 'Chat',
                onPressed: _openChat,
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          if (room != null)
            SafeArea(
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.seatSoftFor(room.turnSeat),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.seat(room.turnSeat),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          if (activePlayer != null) ...<Widget>[
                            AvatarCircle(
                              name: activePlayer.name,
                              seat: activePlayer.seat,
                              size: 32,
                              showBadge: activePlayer.bot,
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              isMyTurn
                                  ? (room.awaitingMove
                                      ? 'Your turn — tap a highlighted token'
                                      : 'Your turn — tap the dice!')
                                  : "${activePlayer?.name ?? 'Player'}'s turn",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(color: AppColors.textPrimary),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.seat(room.turnSeat),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_controller.secondsLeft}s',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: LudoBoard(
                          room: room,
                          movable: _controller.movableTokens,
                          turnSeat: room.turnSeat,
                          onTokenTap: (int index) {
                            if (isMyTurn && room.dice != null) {
                              _controller.moveToken(index);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      children: <Widget>[
                        DiceWidget(
                          value: room.dice,
                          onTap: _rollDice,
                          rolling: _controller.rolling,
                          enabled: isMyTurn && !room.awaitingMove,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: room.players.map((RoomPlayer p) {
                              return PlayerPill(
                                player: p,
                                tokens: room.tokens[p.seat],
                                active: room.turnSeat == p.seat,
                                compact: true,
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            const Center(child: Text('No active match')),
          if (_isChatOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeChat,
                child: const ColoredBox(color: Colors.black26),
              ),
            ),
          ChatPanel(
            controller: _controller,
            onClose: _closeChat,
            isOpen: _isChatOpen,
          ),
        ],
      ),
    );
  }
}
