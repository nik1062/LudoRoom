import 'package:flutter/material.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppState _app = AppState.instance;

  @override
  void initState() {
    super.initState();
    _app.addListener(_onChanged);
  }

  @override
  void dispose() {
    _app.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _editServerUrl() {
    final TextEditingController ctrl =
        TextEditingController(text: _app.serverUrl);
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Game server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Server'),
            ),
            const SizedBox(height: 10),
            Text(
              "Use your computer's LAN IP so every phone can reach it. 10.0.2.2 works on the Android emulator.",
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              _app.setServerUrl(ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmResetStats() {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Reset your stats?'),
        content: const Text(
          'Wins, sixes and cuts on this device will be cleared.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _app.resetStats();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  void _confirmSignOut() {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your wins and sixes stay on this device. You can sign back in any time.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _app.signOut();
              if (mounted) {
                Navigator.of(context)
                    .popUntil((Route<dynamic> r) => r.isFirst);
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String uidShort = _app.uid.length > 6
        ? '${_app.uid.substring(0, 6)}_'
        : _app.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: <Widget>[
            Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                secondary: const _SettingIcon(icon: Icons.dark_mode_outlined),
                title: const Text('Dark mode'),
                subtitle: const Text('Easier on the eyes for late-night games'),
                value: _app.darkMode,
                onChanged: _app.setDarkMode,
              ),
            ),
            const SizedBox(height: 18),
            Text('Game', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: <Widget>[
                  SwitchListTile(
                    secondary: const _SettingIcon(icon: Icons.vibration_rounded),
                    title: const Text('Haptics'),
                    subtitle: const Text(
                      'A small tap when dice roll and tokens move',
                    ),
                    value: _app.hapticsOn,
                    onChanged: _app.setHaptics,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary:
                        const _SettingIcon(icon: Icons.volume_up_outlined),
                    title: const Text('Sounds'),
                    subtitle: const Text('Dice and token sounds'),
                    value: _app.soundOn,
                    onChanged: _app.setSound,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const _SettingIcon(icon: Icons.looks_one_outlined),
                    title: const Text('Relaxed opening'),
                    subtitle: const Text(
                      'Open tokens with a 1 or a 6 instead of only 6',
                    ),
                    value: !_app.unlockWithSixOnly,
                    onChanged: (bool relaxed) =>
                        _app.setUnlockWithSixOnly(!relaxed),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('Game server', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const _SettingIcon(icon: Icons.dns_outlined),
                    title: const Text('Server URL'),
                    subtitle: Text(_app.serverUrl),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _editServerUrl,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const _SettingIcon(icon: Icons.sensors_rounded),
                    title: const Text('Test connection'),
                    subtitle: const Text(
                      'Checks that the Socket.io server is reachable',
                    ),
                    trailing: const Icon(
                      Icons.play_circle_outline_rounded,
                      color: AppColors.primary,
                    ),
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Configured server: ${_app.serverUrl}'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('Account', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const _SettingIcon(icon: Icons.person_outline),
                    title: Text(_app.name),
                    subtitle: Text(_app.authLabel),
                    trailing: Text(
                      uidShort,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const _SettingIcon(icon: Icons.refresh_rounded),
                    title: const Text('Reset my stats'),
                    subtitle: const Text('Wins, sixes and cuts on this device'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _confirmResetStats,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const _SettingIcon(
                      icon: Icons.logout_rounded,
                      danger: true,
                    ),
                    title: const Text(
                      'Sign out',
                      style: TextStyle(color: AppColors.danger),
                    ),
                    subtitle: const Text('Return to the welcome screen'),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.danger,
                    ),
                    onTap: _confirmSignOut,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('About', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const _SettingIcon(icon: Icons.cloud_outlined),
                    title: const Text('Firebase'),
                    subtitle: Text(
                      _app.firebaseReady
                          ? 'Connected'
                          : 'Not configured — running in local mode',
                    ),
                    trailing: const Icon(Icons.info_outline_rounded),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: _SettingIcon(icon: Icons.info_outline_rounded),
                    title: Text('Ludo Room'),
                    subtitle: Text('Version 1.0.0 · build 1'),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: _SettingIcon(icon: Icons.shield_outlined),
                    title: Text('Privacy'),
                    subtitle: Text(
                      'No ads, no trackers, no strangers. Rooms are private by code.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Voice, video and music DJ arrive in V2.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingIcon extends StatelessWidget {
  const _SettingIcon({required this.icon, this.danger = false});

  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: danger
            ? AppColors.danger.withValues(alpha: 0.12)
            : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        size: 20,
        color: danger ? AppColors.danger : AppColors.primary,
      ),
    );
  }
}
