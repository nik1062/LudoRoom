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

  void _editName() {
    final TextEditingController ctrl = TextEditingController(text: _app.name);
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Update name'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 18,
          decoration: const InputDecoration(labelText: 'Nickname'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              _app.updateName(ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<LeaderboardEntry> entries = _app.leaderboard;
    final int winRate = _app.gamesPlayed == 0
        ? 0
        : ((_app.wins / _app.gamesPlayed) * 100).round();
    final String sixesPerGame = _app.gamesPlayed == 0
        ? '—'
        : (_app.sixes / _app.gamesPlayed).toStringAsFixed(1);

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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        GestureDetector(
                          onTap: () =>
                              _app.setAvatarSeat((_app.avatarSeat + 1) % 4),
                          child: AvatarCircle(
                            name: _app.name,
                            seat: _app.avatarSeat,
                            size: 54,
                            showBadge: true,
                            badgeIcon: Icons.palette_outlined,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      _app.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                    onPressed: _editName,
                                  ),
                                ],
                              ),
                              Text(
                                _app.authLabel,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        _GridStat(value: '${_app.wins}', label: 'Wins'),
                        _GridStat(value: '${_app.gamesPlayed}', label: 'Games'),
                        _GridStat(value: '$winRate%', label: 'Win rate'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        _GridStat(value: '${_app.sixes}', label: 'Sixes'),
                        _GridStat(value: '${_app.kills}', label: 'Cuts'),
                        _GridStat(value: sixesPerGame, label: 'Sixes / game'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'Top players',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _app.canUseCloudLeaderboard ? 'Cloud' : 'This device',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: <Widget>[
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 42,
                        color: AppColors.primary.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No games played yet',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Finish a game to claim the first spot.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play a game'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadii.button),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...List<Widget>.generate(entries.length, (int index) {
                final LeaderboardEntry entry = entries[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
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
                          Text(
                            '#${index + 1}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: AppColors.primary),
                          ),
                          const SizedBox(width: 8),
                          AvatarCircle(
                            name: entry.name,
                            seat: index % 4,
                            size: 38,
                          ),
                        ],
                      ),
                      title: Text(
                        entry.isMe ? '${entry.name} (You)' : entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${entry.gamesPlayed} games · ${entry.kills} cuts · ${entry.sixes} sixes',
                      ),
                      trailing: Text(
                        '${entry.wins}W',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: AppColors.primary),
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 12),
            Text(
              'Stats are stored on this device. Add Firebase keys to sync across phones.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _GridStat extends StatelessWidget {
  const _GridStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: <Widget>[
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
