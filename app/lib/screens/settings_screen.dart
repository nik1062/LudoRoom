import 'package:flutter/material.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppState _app = AppState.instance;
  late final TextEditingController _nameController;
  late final TextEditingController _serverController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _app.name);
    _serverController = TextEditingController(text: _app.serverUrl);
    _app.addListener(_onChanged);
  }

  @override
  void dispose() {
    _app.removeListener(_onChanged);
    _nameController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Profile',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          AvatarCircle(
                            name: _app.name,
                            seat: _app.avatarSeat,
                            size: 52,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Display Name',
                              ),
                              onSubmitted: _app.updateName,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: () {
                              _app.updateName(_nameController.text);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Name updated')),
                              );
                            },
                            icon: const Icon(Icons.check_rounded),
                            tooltip: 'Save name',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Avatar Color',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List<Widget>.generate(4, (int seat) {
                          final bool selected = _app.avatarSeat == seat;
                          return GestureDetector(
                            onTap: () => _app.setAvatarSeat(seat),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 18,
                                backgroundColor: AppColors.seat(seat),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: <Widget>[
                    SwitchListTile(
                      title: const Text('Dark Mode'),
                      subtitle: const Text('Use dark purple theme'),
                      value: _app.darkMode,
                      onChanged: _app.setDarkMode,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Sound Effects'),
                      value: _app.soundOn,
                      onChanged: _app.setSound,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Haptic Feedback'),
                      value: _app.hapticsOn,
                      onChanged: _app.setHaptics,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Unlock Token Only on 6'),
                      subtitle: const Text('Classic Ludo rule'),
                      value: _app.unlockWithSixOnly,
                      onChanged: _app.setUnlockWithSixOnly,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Multiplayer Server',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _serverController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Server URL',
                        ),
                      ),
                      const SizedBox(height: 10),
                      AppButton(
                        label: 'Save Server URL',
                        variant: AppButtonVariant.secondary,
                        height: 46,
                        onPressed: () {
                          _app.setServerUrl(_serverController.text);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Server URL saved')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AppButton(
                label: 'Reset Local Stats',
                icon: Icons.restart_alt_rounded,
                variant: AppButtonVariant.ghost,
                onPressed: () async {
                  await _app.resetStats();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Local stats cleared')),
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Sign Out',
                icon: Icons.logout_rounded,
                variant: AppButtonVariant.danger,
                onPressed: () async {
                  await _app.signOut();
                  if (context.mounted) {
                    Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
