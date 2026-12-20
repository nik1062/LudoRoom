import 'package:flutter/material.dart';
import 'package:ludo_room/models/leaderboard_entry.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final AppState _app = AppState.instance;

  @override
  void initState() {
    super.initState();
    _app.addListener(_onChanged);
    _app.refreshLeaderboard();
  }

  @override
  void dispose() {
    _app.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final List<LeaderboardEntry> entries = _app.leaderboard;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Leaderboard'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _app.refreshLeaderboard,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _app.refreshLeaderboard,
        child: entries.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  const SizedBox(height: 64),
                  const Icon(
                    Icons.emoji_events_outlined,
                    size: 64,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No matches recorded yet',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Play a match to appear on the leaderboard.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (BuildContext context, int index) {
                  final LeaderboardEntry entry = entries[index];
                  final Color? medalColor = switch (index) {
                    0 => AppColors.accent,
                    1 => const Color(0xFFB0BEC5),
                    2 => const Color(0xFFCD7F32),
                    _ => null,
                  };
                  return Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      side: entry.isMe
                          ? const BorderSide(color: AppColors.primary, width: 2)
                          : BorderSide.none,
                    ),
                    child: ListTile(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SizedBox(
                            width: 28,
                            child: Text(
                              '#${index + 1}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: medalColor ?? AppColors.textMuted,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AvatarCircle(
                            name: entry.name,
                            seat: index % 4,
                            size: 40,
                          ),
                        ],
                      ),
                      title: Text(
                        entry.isMe ? '${entry.name} (You)' : entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Text(
                        '${entry.gamesPlayed} games • ${entry.kills} kills • ${entry.sixes} sixes',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            '${entry.wins}W',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: AppColors.primary),
                          ),
                          Text(
                            '${(entry.winRate * 100).round()}%',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
