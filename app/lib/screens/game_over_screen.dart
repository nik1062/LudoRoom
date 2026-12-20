import 'package:flutter/material.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class GameOverScreen extends StatefulWidget {
  const GameOverScreen({super.key});

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  final GameController _controller = GameController.instance;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final RoomState? room = _controller.room;
    final List<int> ranking = room?.ranking ?? <int>[];
    final RoomPlayer? winner = (room != null && ranking.isNotEmpty)
        ? room.playerBySeat(ranking.first)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Match Results'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (BuildContext context, Widget? child) {
                      final double scale = 0.96 + (_pulse.value * 0.08);
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            AppColors.primary,
                            AppColors.primaryDark,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        children: <Widget>[
                          const Icon(
                            Icons.emoji_events_rounded,
                            size: 64,
                            color: AppColors.accent,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            winner != null
                                ? '${winner.name} Wins!'
                                : 'Game Over!',
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            winner != null
                                ? '${AppColors.seatNames[winner.seat % 4]} team victory'
                                : 'Thanks for playing Ludo Room',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (room != null && ranking.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 20),
                    Text(
                      'Standings',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    ...List<Widget>.generate(ranking.length, (int i) {
                      final RoomPlayer? p = room.playerBySeat(ranking[i]);
                      if (p == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            leading: AvatarCircle(
                              name: p.name,
                              seat: p.seat,
                              showBadge: p.bot,
                            ),
                            title: Text(p.name),
                            subtitle: Text(
                              '${AppColors.seatNames[p.seat % 4]} • ${_controller.roomWinsForSeat(p.seat)} wins • ${_controller.killsForSeat(p.seat)} cuts',
                            ),
                            trailing: Text(
                              '#${i + 1}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: i == 0
                                        ? AppColors.accent
                                        : AppColors.primary,
                                  ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 24),
                  if (room != null) ...<Widget>[
                    AppButton(
                      label: 'Play Again',
                      icon: Icons.replay_rounded,
                      onPressed: () => _controller.rematch(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  AppButton(
                    label: 'Back to Home',
                    icon: Icons.home_rounded,
                    variant: AppButtonVariant.secondary,
                    onPressed: () {
                      _controller.resetRoom();
                      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
