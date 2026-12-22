import 'package:flutter/material.dart';
import 'package:ludo_room/screens/create_join_screen.dart';
import 'package:ludo_room/screens/game_over_screen.dart';
import 'package:ludo_room/screens/game_screen.dart';
import 'package:ludo_room/screens/leaderboard_screen.dart';
import 'package:ludo_room/screens/lobby_screen.dart';
import 'package:ludo_room/screens/room_leaderboard_screen.dart';
import 'package:ludo_room/screens/settings_screen.dart';
import 'package:ludo_room/services/saved_rooms_store.dart';
import 'package:ludo_room/services/update_service.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final GameController _controller = GameController.instance;
  final AppState _app = AppState.instance;
  final UpdateService _updates = UpdateService.instance;
  final SavedRoomsStore _saved = SavedRoomsStore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onChanged);
    _app.addListener(_onChanged);
    _updates.addListener(_onChanged);
    _saved.addListener(_onChanged);
    _saved.init().then((_) => _saved.syncFromServer());
    _updates.checkForUpdates();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onChanged);
    _app.removeListener(_onChanged);
    _updates.removeListener(_onChanged);
    _saved.removeListener(_onChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _updates.checkForUpdates();
    }
  }

  Future<void> _rejoinSaved(SavedRoomRecord record) async {
    _app.feedbackTap();
    if (!record.online) {
      final bool ok = await _controller.createRoom(
        players: record.playerCount,
        online: false,
      );
      if (ok && mounted) {
        await _controller.startGame();
      }
      return;
    }
    final bool ok = await _controller.joinRoom(record.code, online: true);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const LobbyScreen()),
      );
    } else if (_controller.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_controller.error!)),
      );
    }
  }

  void _showUpdateDialog(UpdateInfo info) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Update Available (v${info.version})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ...info.notes.map((String n) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $n'),
                )),
            const SizedBox(height: 8),
            SelectableText(
              info.downloadUrl,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _startOffline(int players) async {
    _app.feedbackTap();
    final bool ok = await _controller.createRoom(players: players, online: false);
    if (ok) {
      await _controller.startGame();
    }
  }

  void _showOfflineSheet() {
    _app.feedbackTap();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Play on this phone',
                  style: Theme.of(sheetContext).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'You + smart bots. Great for learning the board or playing offline.',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _startOffline(2);
                  },
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: const Text('2 players (you vs bot)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    side: const BorderSide(color: AppColors.primary, width: 1.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.button),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _startOffline(3);
                  },
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: const Text('3 players (you + 2 bots)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    side: const BorderSide(color: AppColors.primary, width: 1.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.button),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _startOffline(4);
                  },
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: const Text('4 players (you + 3 bots)'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.button),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showComingSoon(String feature) {
    _app.feedbackTap();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is coming in V2!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final room = _controller.room;
    if (room != null && room.isPlaying) {
      return const GameScreen();
    }
    if (room != null && room.isFinished) {
      return const GameOverScreen();
    }

    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color cardBg = dark ? AppColors.darkSurface : AppColors.surface;
    final Color borderCol = dark
        ? Colors.white12
        : AppColors.primary.withValues(alpha: 0.08);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Top Greeting + Leaderboard + Settings
                  Row(
                    children: <Widget>[
                      AvatarCircle(
                        name: _app.name,
                        seat: _app.avatarSeat,
                        size: 46,
                        avatarId: _app.avatarId,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Hi, ${_app.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              '${_app.wins} wins · ${_app.gamesPlayed} games',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeaderIconButton(
                        icon: Icons.emoji_events_outlined,
                        tooltip: 'Leaderboard',
                        cardBg: cardBg,
                        borderColor: borderCol,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LeaderboardScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeaderIconButton(
                        icon: Icons.settings_outlined,
                        tooltip: 'Settings',
                        cardBg: cardBg,
                        borderColor: borderCol,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SettingsScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  if (_updates.shouldPrompt && _updates.available != null) ...<Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.seatSoftFor(2),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.accent),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Icon(
                                Icons.system_update_rounded,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'New update v${_updates.available!.version} available!',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              FilledButton(
                                onPressed: () =>
                                    _showUpdateDialog(_updates.available!),
                                child: const Text('Update'),
                              ),
                              const SizedBox(width: 10),
                              TextButton(
                                onPressed: _updates.skipForLater,
                                child: const Text('Skip for later'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Purple Hero Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          Color(0xFF7B5CF5),
                          AppColors.primary,
                          AppColors.primaryDark,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.30),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'PLAY TOGETHER',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.casino_rounded,
                                size: 19,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Start a room with\nyour friends',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontSize: 25,
                                height: 1.18,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '4 seats · live moves · rematch forever',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: Colors.white70),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: FilledButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const CreateJoinScreen(
                                      startOnJoinTab: false,
                                    ),
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primary,
                                  minimumSize: const Size(0, 52),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Text(
                                  'Create room',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const CreateJoinScreen(
                                      startOnJoinTab: true,
                                    ),
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.14),
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.45),
                                  ),
                                  minimumSize: const Size(0, 52),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Text(
                                  'Join with\ncode',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Play offline card
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    onTap: _showOfflineSheet,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        border: Border.all(color: borderCol),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.seatSoftFor(2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.smart_toy_outlined,
                              color: Color(0xFFD49B00),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Play offline',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Practice against bots — no internet needed',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: dark
                                ? AppColors.darkMuted
                                : AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3-card stats row: Wins, Sixes, Cuts
                  Row(
                    children: <Widget>[
                      _MiniStatCard(
                        icon: Icons.emoji_events_outlined,
                        value: '${_app.wins}',
                        label: 'Wins',
                        cardBg: cardBg,
                        borderColor: borderCol,
                      ),
                      const SizedBox(width: 10),
                      _MiniStatCard(
                        icon: Icons.casino_outlined,
                        value: '${_app.sixes}',
                        label: 'Sixes',
                        cardBg: cardBg,
                        borderColor: borderCol,
                      ),
                      const SizedBox(width: 10),
                      _MiniStatCard(
                        icon: Icons.content_cut_rounded,
                        value: '${_app.kills}',
                        label: 'Cuts',
                        cardBg: cardBg,
                        borderColor: borderCol,
                      ),
                    ],
                  ),
                  if (_saved.rooms.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 20),
                    Text(
                      'Saved rooms',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    ..._saved.rooms.take(5).map((SavedRoomRecord rec) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderCol),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.meeting_room_outlined,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      rec.code,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      '${rec.playerCount} seats · ${rec.online ? 'online' : 'offline'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.leaderboard_outlined,
                                  color: AppColors.primary,
                                ),
                                tooltip: 'Room Leaderboard',
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RoomLeaderboardScreen(
                                      roomCode: rec.code,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.danger,
                                ),
                                tooltip: 'Delete saved room',
                                onPressed: () async {
                                  final bool? ok = await showDialog<bool>(
                                    context: context,
                                    builder: (BuildContext ctx) => AlertDialog(
                                      title: const Text('Delete saved room?'),
                                      content: Text(
                                        'Remove ${rec.code} and its saved history from your list?',
                                      ),
                                      actions: <Widget>[
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(false),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(true),
                                          style: TextButton.styleFrom(
                                            foregroundColor: AppColors.danger,
                                          ),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await _saved.deleteRoom(rec.code);
                                  }
                                },
                              ),
                              FilledButton.tonal(
                                onPressed: () => _rejoinSaved(rec),
                                child: const Text('Rejoin'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 20),

                  // Coming in V2
                  Text(
                    'Coming in V2',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      _V2Card(
                        icon: Icons.mic_none_rounded,
                        label: 'Voice',
                        cardBg: cardBg,
                        borderColor: borderCol,
                        onTap: () => _showComingSoon('Voice chat'),
                      ),
                      const SizedBox(width: 10),
                      _V2Card(
                        icon: Icons.videocam_outlined,
                        label: 'Video',
                        cardBg: cardBg,
                        borderColor: borderCol,
                        onTap: () => _showComingSoon('Video chat'),
                      ),
                      const SizedBox(width: 10),
                      _V2Card(
                        icon: Icons.music_note_rounded,
                        label: 'Music DJ',
                        cardBg: cardBg,
                        borderColor: borderCol,
                        onTap: () => _showComingSoon('Music DJ'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Footer
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.visibility_off_outlined,
                        size: 15,
                        color: dark ? AppColors.darkMuted : AppColors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Private rooms only · invite with a code',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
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

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.cardBg,
    required this.borderColor,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color cardBg;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Icon(icon, color: AppColors.primary, size: 22),
        ),
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  const _MiniStatCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.cardBg,
    required this.borderColor,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color cardBg;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(height: 10),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _V2Card extends StatelessWidget {
  const _V2Card({
    required this.icon,
    required this.label,
    required this.cardBg,
    required this.borderColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color cardBg;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: <Widget>[
              Icon(icon, color: AppColors.textMuted, size: 22),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppColors.seatSoftFor(2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'V2',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
