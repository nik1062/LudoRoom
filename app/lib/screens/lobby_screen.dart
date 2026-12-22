import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ludo_room/models/room_state.dart';
import 'package:ludo_room/screens/game_screen.dart';
import 'package:ludo_room/screens/room_leaderboard_screen.dart';
import 'package:ludo_room/services/buddies_store.dart';
import 'package:ludo_room/state/app_state.dart';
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

  Future<void> _confirmQuitRoom() async {
    final bool? quit = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Quit Room?'),
        content: const Text('Do you want to leave this room?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (quit == true) {
      await _controller.leaveRoom();
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  void _copyInvite(RoomState room) {
    Clipboard.setData(
      ClipboardData(
        text: 'Join my Ludo Room! Room Code: ${room.code}',
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Invite copied! Share code ${room.code} with friends.'),
      ),
    );
  }

  void _openBuddiesModal(RoomState room) {
    final BuddiesStore store = BuddiesStore.instance;
    store.init();
    final TextEditingController searchCtrl = TextEditingController();
    final TextEditingController addCtrl = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        return DefaultTabController(
          length: 2,
          child: StatefulBuilder(
            builder: (BuildContext mCtx, StateSetter setMState) {
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  0,
                  18,
                  MediaQuery.of(mCtx).viewInsets.bottom + 20,
                ),
                child: SizedBox(
                  height: 390,
                  child: Column(
                    children: <Widget>[
                      TabBar(
                        labelColor: AppColors.primary,
                        indicatorColor: AppColors.primary,
                        tabs: <Tab>[
                          Tab(text: 'Buddies (${store.buddies.length})'),
                          const Tab(text: 'Share Code'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TabBarView(
                          children: <Widget>[
                            ListenableBuilder(
                              listenable: store,
                              builder: (BuildContext _, Widget? _) {
                                final String q =
                                    searchCtrl.text.trim().toLowerCase();
                                final List<Buddy> filtered = store.buddies
                                    .where((Buddy b) =>
                                        q.isEmpty ||
                                        b.name.toLowerCase().contains(q))
                                    .toList();
                                return Column(
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: TextField(
                                            controller: addCtrl,
                                            decoration: const InputDecoration(
                                              hintText: 'Add friend name...',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        FilledButton(
                                          onPressed: () async {
                                            await store.addBuddy(addCtrl.text);
                                            addCtrl.clear();
                                            setMState(() {});
                                          },
                                          child: const Text('Add'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: searchCtrl,
                                      onChanged: (_) => setMState(() {}),
                                      decoration: const InputDecoration(
                                        hintText: 'Search your buddy...',
                                        prefixIcon: Icon(Icons.search_rounded),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Expanded(
                                      child: filtered.isEmpty
                                          ? const Center(
                                              child: Text(
                                                'No buddies yet! Add a friend above.',
                                                textAlign: TextAlign.center,
                                              ),
                                            )
                                          : ListView.builder(
                                              itemCount: filtered.length,
                                              itemBuilder:
                                                  (BuildContext _, int i) {
                                                final Buddy b = filtered[i];
                                                return ListTile(
                                                  leading: AvatarCircle(
                                                    name: b.name,
                                                    seat: b.seat,
                                                    size: 36,
                                                  ),
                                                  title: Text(b.name),
                                                  trailing: FilledButton.tonal(
                                                    onPressed: () {
                                                      _copyInvite(room);
                                                      Navigator.of(mCtx).pop();
                                                    },
                                                    child: const Text('Invite'),
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Text(
                                  room.code,
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 4,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Share this code with friends so they can join or rejoin anytime.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 18),
                                AppButton(
                                  label: 'Copy Invite Link',
                                  icon: Icons.copy_rounded,
                                  onPressed: () {
                                    _copyInvite(room);
                                    Navigator.of(mCtx).pop();
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final RoomState? room = _controller.room;
    if (room != null && room.isPlaying) {
      return const GameScreen();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_controller.isOnline ? 'ONLINE MULTIPLAYER' : 'ROOM LOBBY'),
        leading: room != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _confirmQuitRoom,
              )
            : null,
        actions: <Widget>[
          if (room != null)
            IconButton(
              icon: const Icon(Icons.leaderboard_outlined),
              tooltip: 'Room Leaderboard',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RoomLeaderboardScreen(roomCode: room.code),
                ),
              ),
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
                      child: Column(
                        children: <Widget>[
                          Row(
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
                                onPressed: () => _copyInvite(room),
                                icon: const Icon(Icons.share_rounded),
                                tooltip: 'Share room code',
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Share this room code with friends and ask them to join',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'VS',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Choose your seat',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List<Widget>.generate(4, (int seat) {
                        final RoomPlayer? holder = room.playerBySeat(seat);
                        final bool isMine =
                            holder != null && holder.uid == AppState.instance.uid;
                        final bool taken = holder != null && !isMine;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              onTap: taken
                                  ? null
                                  : () => _controller.selectSeat(seat),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: isMine
                                      ? AppColors.seatSoftFor(seat)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isMine
                                        ? AppColors.seat(seat)
                                        : Colors.grey.withValues(alpha: 0.3),
                                    width: isMine ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: <Widget>[
                                    CircleAvatar(
                                      radius: 12,
                                      backgroundColor: taken
                                          ? Colors.grey
                                          : AppColors.seat(seat),
                                      child: Icon(
                                        isMine
                                            ? Icons.check_rounded
                                            : (taken
                                                ? Icons.lock_outline_rounded
                                                : Icons.event_seat_rounded),
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      AppColors.seatNames[seat],
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Players (${room.players.length}/4)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    ...List<Widget>.generate(4, (int idx) {
                      if (idx < room.players.length) {
                        final RoomPlayer player = room.players[idx];
                        final bool isHostSeat = player.uid == room.hostId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Card(
                            child: ListTile(
                              onTap: player.uid == AppState.instance.uid
                                  ? null
                                  : () => showDialog<void>(
                                        context: context,
                                        builder: (BuildContext ctx) => AlertDialog(
                                          title: Text(player.name),
                                          content: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              AvatarCircle(
                                                name: player.name,
                                                seat: player.seat,
                                                size: 64,
                                                showBadge: player.bot,
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                '${AppColors.seatNames[player.seat % 4]} seat',
                                              ),
                                            ],
                                          ),
                                          actions: <Widget>[
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(ctx).pop(),
                                              child: const Text('Close'),
                                            ),
                                            if (!player.bot)
                                              FilledButton.icon(
                                                onPressed: () async {
                                                  await BuddiesStore.instance
                                                      .addBuddy(
                                                    player.name,
                                                    seat: player.seat,
                                                  );
                                                  if (ctx.mounted) {
                                                    Navigator.of(ctx).pop();
                                                  }
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          'Added ${player.name} to Buddies!',
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                },
                                                icon: const Icon(
                                                  Icons.person_add_alt_1_rounded,
                                                ),
                                                label: const Text('Add Buddy'),
                                              ),
                                          ],
                                        ),
                                      ),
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
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppColors.primarySoft,
                              child: const Icon(
                                Icons.person_add_alt_1_rounded,
                                color: AppColors.primary,
                              ),
                            ),
                            title: const Text('Empty seat'),
                            subtitle: const Text('Tap to invite buddies'),
                            trailing: const Icon(
                              Icons.add_circle_outline_rounded,
                              color: AppColors.primary,
                            ),
                            onTap: () => _openBuddiesModal(room),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    if (_controller.isHost) ...<Widget>[
                      Card(
                        child: SwitchListTile(
                          value: _controller.allowBots,
                          onChanged: _controller.setAllowBots,
                          title: const Text('Enable Bots'),
                          subtitle: Text(
                            _controller.allowBots
                                ? 'Allow AI bots to fill empty seats'
                                : 'Start with joined players only (2–4)',
                          ),
                          secondary: const Icon(
                            Icons.smart_toy_outlined,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_controller.isHost &&
                        _controller.allowBots &&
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
