import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/screens/chat_screen.dart';
import 'package:ludo_room/screens/game_over_screen.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/dice_widget.dart';
import 'package:ludo_room/widgets/ludo_board.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final GameController _controller = GameController.instance;
  final AppState _app = AppState.instance;
  bool _isChatOpen = false;
  bool _resultBannerDone = false;
  Timer? _resultTimer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final RoomState? r = _controller.room;
    if (r != null && r.isFinished && !_resultBannerDone && _resultTimer == null) {
      _resultTimer = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        setState(() => _resultBannerDone = true);
      });
    } else if (r == null || !r.isFinished) {
      _resultTimer?.cancel();
      _resultTimer = null;
      _resultBannerDone = false;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _resultTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _rollDice() => _controller.roll();

  void _openChat() => setState(() => _isChatOpen = true);

  void _closeChat() {
    _controller.pendingChat.value = 0;
    setState(() => _isChatOpen = false);
  }

  Future<void> _confirmLeave() async {
    final bool? leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext dCtx, StateSetter setDState) {
          return AlertDialog(
            title: const Text('QUIT GAME?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('Your opponent will win if you quit!'),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    IconButton.outlined(
                      onPressed: () {
                        _app.setSound(!_app.soundOn);
                        setDState(() {});
                      },
                      icon: Icon(
                        _app.soundOn
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        color: AppColors.primary,
                      ),
                      tooltip: 'Sound',
                    ),
                    const SizedBox(width: 12),
                    IconButton.outlined(
                      onPressed: () {
                        _app.setHaptics(!_app.hapticsOn);
                        setDState(() {});
                      },
                      icon: Icon(
                        _app.hapticsOn
                            ? Icons.vibration_rounded
                            : Icons.mobile_off_rounded,
                        color: AppColors.primary,
                      ),
                      tooltip: 'Haptics',
                    ),
                  ],
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(false),
                child: const Text('No'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dCtx).pop(true),
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                child: const Text('Yes'),
              ),
            ],
          );
        },
      ),
    );
    if (leave == true) {
      await _controller.leaveRoom();
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  void _showHowToPlay() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'How to play',
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                const _RuleRow(
                  icon: Icons.casino_outlined,
                  title: 'Roll a 6 to open',
                  subtitle:
                      'A token leaves the base on a 6 (or on a 1 when the relaxed rule is on in Settings).',
                ),
                const _RuleRow(
                  icon: Icons.directions_walk_rounded,
                  title: 'Move clockwise',
                  subtitle:
                      'Tap a glowing token after rolling. It walks its coloured home lane to the centre.',
                ),
                const _RuleRow(
                  icon: Icons.content_cut_rounded,
                  title: 'Cut opponents',
                  subtitle:
                      'Landing on an opponent sends their token back to the base — and gives you an extra turn.',
                ),
                const _RuleRow(
                  icon: Icons.replay_rounded,
                  title: 'Roll a 6, roll again',
                  subtitle: 'Three sixes in a row cancels your turn.',
                ),
                const _RuleRow(
                  icon: Icons.shield_outlined,
                  title: 'Safe cells',
                  subtitle:
                      'Coloured start squares and star cells cannot be cut.',
                ),
                const _RuleRow(
                  icon: Icons.emoji_events_outlined,
                  title: 'Win',
                  subtitle:
                      'Bring all four tokens home first to win. Rematch is unlimited.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.button),
                    ),
                  ),
                  child: const Text('Got it'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final RoomState? room = _controller.room;
    if (room != null && room.isFinished && _resultBannerDone) {
      return const GameOverScreen();
    }

    final bool isMyTurn = room != null && _controller.isMyTurn;
    final RoomPlayer? activePlayer = room?.turnPlayer;
    final String latestLog = _controller.log.isNotEmpty
        ? _controller.log.last
        : '${activePlayer?.name ?? 'Player'} starts!';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && room != null) {
          _confirmLeave();
        }
      },
      child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xFF0E2556),
              Color(0xFF15367A),
              Color(0xFF0B1D44),
            ],
          ),
        ),
        child: Stack(
          children: <Widget>[
            if (room != null)
              SafeArea(
                child: Column(
                  children: <Widget>[
                    // Top Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                      child: Row(
                        children: <Widget>[
                          IconButton(
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                            tooltip: 'Leave Match',
                            onPressed: _confirmLeave,
                          ),
                          Expanded(
                            child: Column(
                              children: <Widget>[
                                Text(
                                  room.code,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(color: Colors.white),
                                ),
                                Text(
                                  '${room.playerCount} players · ${_controller.isOnline ? 'online' : 'offline'}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          _TimerRing(
                            seconds: _controller.secondsLeft,
                            color: AppColors.seat(room.turnSeat),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.help_outline_rounded,
                              color: Colors.white,
                            ),
                            tooltip: 'How to play',
                            onPressed: _showHowToPlay,
                          ),
                          ValueListenableBuilder<int>(
                            valueListenable: _controller.pendingChat,
                            builder: (BuildContext _, int unread, Widget? _) {
                              return IconButton(
                                icon: Badge(
                                  isLabelVisible: unread > 0,
                                  label: Text('$unread'),
                                  child: const Icon(
                                    Icons.chat_bubble_outline,
                                    color: Colors.white,
                                  ),
                                ),
                                tooltip: 'Chat',
                                onPressed: _openChat,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    // Player Pills Row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: room.players.map((RoomPlayer p) {
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: PlayerPill(
                                player: p,
                                tokens: room.tokens[p.seat],
                                active: room.turnSeat == p.seat,
                                compact: true,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    // Ludo Board
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppColors.accent,
                                width: 2,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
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
                      ),
                    ),
                    // Turn + Dice Card
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isMyTurn
                                ? AppColors.accent
                                : Colors.white.withValues(alpha: 0.18),
                            width: isMyTurn ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: AppColors.seat(room.turnSeat),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          isMyTurn
                                              ? 'Your turn'
                                              : "${activePlayer?.name ?? 'Player'}'s turn",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isMyTurn
                                        ? (room.awaitingMove
                                            ? 'Tap a glowing token to move'
                                            : 'Tap the dice to roll (60s turn timer)')
                                        : 'Waiting for move...',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (isMyTurn && !room.awaitingMove)
                                  TweenAnimationBuilder<double>(
                                    tween: Tween<double>(begin: -4, end: 1),
                                    duration: const Duration(milliseconds: 350),
                                    builder: (
                                      BuildContext _,
                                      double dy,
                                      Widget? child,
                                    ) {
                                      return Transform.translate(
                                        offset: Offset(0, dy),
                                        child: child,
                                      );
                                    },
                                    child: const Icon(
                                      Icons.arrow_downward_rounded,
                                      size: 16,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                DiceWidget(
                                  value: room.dice,
                                  onTap: _rollDice,
                                  rolling: _controller.rolling,
                                  enabled: isMyTurn && !room.awaitingMove,
                                  accentColor: AppColors.seat(room.turnSeat),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Status Log Pill
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                latestLog,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Quick Emoji + Chat Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          ...<String>['😂', '👍', '🎲', '🔥'].map((String e) {
                            return InkWell(
                              onTap: () => _controller.sendChat(e),
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Text(
                                  e,
                                  style: const TextStyle(fontSize: 20),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(width: 6),
                          TextButton.icon(
                            onPressed: _openChat,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.chat_bubble_outline,
                              size: 16,
                            ),
                            label: const Text('Chat'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else
              const Center(
                child: Text(
                  'No active match',
                  style: TextStyle(color: Colors.white),
                ),
              ),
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
            if (room != null && room.isFinished && !_resultBannerDone)
              Positioned.fill(
                child: _MatchResultBanner(
                  winnerSeat: room.winnerSeat ?? 0,
                  mySeat: _controller.mySeat,
                  isLocalPassAndPlay: _controller.isLocalPassAndPlay,
                  onContinue: () {
                    _resultTimer?.cancel();
                    setState(() => _resultBannerDone = true);
                  },
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _MatchResultBanner extends StatelessWidget {
  const _MatchResultBanner({
    required this.winnerSeat,
    required this.mySeat,
    required this.isLocalPassAndPlay,
    required this.onContinue,
  });

  final int winnerSeat;
  final int mySeat;
  final bool isLocalPassAndPlay;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final Color seatColor = AppColors.seat(winnerSeat);
    final String seatName = AppColors.seatNames[winnerSeat % 4];
    final bool iWon = !isLocalPassAndPlay && mySeat >= 0 && winnerSeat == mySeat;

    final String headline = isLocalPassAndPlay || mySeat < 0
        ? '$seatName Won!'
        : (iWon ? 'You Won!' : 'You Lost');
    final String sub = isLocalPassAndPlay || mySeat < 0
        ? 'Victory for $seatName team'
        : (iWon ? 'All 4 tokens home!' : '$seatName finished first');

    return GestureDetector(
      onTap: onContinue,
      child: Container(
        color: Colors.black.withValues(alpha: 0.65),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: iWon || isLocalPassAndPlay || mySeat < 0
                  ? <Color>[seatColor, AppColors.primaryDark]
                  : const <Color>[Color(0xFF3A2D5C), Color(0xFF1F1638)],
            ),
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 2,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                iWon || isLocalPassAndPlay || mySeat < 0
                    ? Icons.emoji_events_rounded
                    : Icons.sentiment_dissatisfied_rounded,
                size: 56,
                color: iWon || isLocalPassAndPlay || mySeat < 0
                    ? AppColors.accent
                    : Colors.white70,
              ),
              const SizedBox(height: 12),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                sub,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white70,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimerRing extends StatelessWidget {
  const _TimerRing({required this.seconds, required this.color});

  final int seconds;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CircularProgressIndicator(
            value: (seconds.clamp(0, 60)) / 60.0,
            strokeWidth: 3,
            color: color,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
          ),
          Text(
            '$seconds',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
