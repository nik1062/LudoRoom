import 'package:flutter/material.dart';
import 'package:ludo_room/screens/lobby_screen.dart';
import 'package:ludo_room/state/game_controller.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';

class CreateJoinScreen extends StatefulWidget {
  const CreateJoinScreen({super.key, this.startOnJoinTab = false});

  final bool startOnJoinTab;

  @override
  State<CreateJoinScreen> createState() => _CreateJoinScreenState();
}

class _CreateJoinScreenState extends State<CreateJoinScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _codeController = TextEditingController();
  final GameController _controller = GameController.instance;
  int _players = 4;
  bool _online = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.startOnJoinTab ? 1 : 0,
    );
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _tabs.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _createRoom() async {
    _controller.clearMessages();
    final bool ok = await _controller.createRoom(
      players: _players,
      online: _online,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const LobbyScreen()),
      );
    } else if (_controller.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_controller.error!)),
      );
    }
  }

  Future<void> _joinRoom() async {
    _controller.clearMessages();
    final String code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid room code.')),
      );
      return;
    }
    final bool ok = await _controller.joinRoom(code, online: true);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const LobbyScreen()),
      );
    } else if (_controller.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_controller.error!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Room Setup'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.primary,
          labelColor: AppColors.primary,
          tabs: const <Tab>[
            Tab(text: 'Create Room'),
            Tab(text: 'Join Room'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: <Widget>[
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Players',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<int>(
                      segments: const <ButtonSegment<int>>[
                        ButtonSegment<int>(value: 2, label: Text('2')),
                        ButtonSegment<int>(value: 3, label: Text('3')),
                        ButtonSegment<int>(value: 4, label: Text('4')),
                      ],
                      selected: <int>{_players},
                      onSelectionChanged: (Set<int> value) =>
                          setState(() => _players = value.first),
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Online Room'),
                      subtitle: const Text('Invite friends via room code'),
                      value: _online,
                      onChanged: (bool v) => setState(() => _online = v),
                    ),
                    if (_controller.error != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        _controller.error!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ],
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Create Room',
                      icon: Icons.rocket_launch_rounded,
                      loading: _controller.connecting,
                      onPressed: _controller.connecting ? null : _createRoom,
                    ),
                  ],
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Enter Room Code',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _codeController,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 8,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 4,
                      ),
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        hintText: 'ABC123',
                        counterText: '',
                      ),
                    ),
                    if (_controller.error != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        _controller.error!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ],
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Join Room',
                      icon: Icons.login_rounded,
                      loading: _controller.connecting,
                      onPressed: _controller.connecting ? null : _joinRoom,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
