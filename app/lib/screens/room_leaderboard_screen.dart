import 'package:flutter/material.dart';
import 'package:ludo_room/services/saved_rooms_store.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class RoomLeaderboardScreen extends StatefulWidget {
  const RoomLeaderboardScreen({super.key, required this.roomCode});

  final String roomCode;

  @override
  State<RoomLeaderboardScreen> createState() => _RoomLeaderboardScreenState();
}

class _RoomLeaderboardScreenState extends State<RoomLeaderboardScreen> {
  List<RoomLeaderboardEntry> _entries = <RoomLeaderboardEntry>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final List<RoomLeaderboardEntry> list =
        await SavedRoomsStore.instance.fetchRoomLeaderboard(widget.roomCode);
    if (!mounted) return;
    setState(() {
      _entries = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Room ${widget.roomCode} Stats'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.emoji_events_outlined,
                          size: 56,
                          color: AppColors.primary.withValues(alpha: 0.45),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No matches finished in this room yet',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    final RoomLeaderboardEntry e = _entries[index];
                    return Card(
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
                              name: e.name,
                              seat: index % 4,
                              size: 40,
                            ),
                          ],
                        ),
                        title: Text(
                          e.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          'Games: ${e.games} · W: ${e.wins} · L: ${e.losses} · D: ${e.draws}',
                        ),
                        trailing: Text(
                          '${e.wins}W',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: AppColors.primary),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
