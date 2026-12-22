import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ludo_room/config/app_config.dart';
import 'package:ludo_room/services/update_service.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/player_pill.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppState _app = AppState.instance;
  final UpdateService _updates = UpdateService.instance;
  late final TextEditingController _serverCtrl =
      TextEditingController(text: _app.serverUrl);

  int _versionTapCount = 0;
  bool _devUnlocked = false;
  bool _testingConnection = false;
  String? _connectionStatus;

  @override
  void initState() {
    super.initState();
    _app.addListener(_onChanged);
    _updates.addListener(_onChanged);
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _app.removeListener(_onChanged);
    _updates.removeListener(_onChanged);
    super.dispose();
  }

  void _handleVersionTap() {
    if (!_devUnlocked) {
      _versionTapCount += 1;
      if (_versionTapCount >= 5) {
        setState(() => _devUnlocked = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Developer server settings unlocked'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      if (_versionTapCount > 1) return;
    }
    if (_updates.hasUpdate) {
      _showUpdateDialog(_updates.available!);
    } else {
      _showWhatsNew();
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
          FilledButton.icon(
            onPressed: () async {
              final ScaffoldMessengerState messenger =
                  ScaffoldMessenger.of(context);
              final NavigatorState nav = Navigator.of(ctx);
              await Clipboard.setData(ClipboardData(text: info.downloadUrl));
              if (!mounted) return;
              nav.pop();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Download link copied — open it in your browser'),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy Link'),
          ),
        ],
      ),
    );
  }

  Future<void> _testServerConnection() async {
    final String raw = _serverCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (raw.isEmpty) return;
    setState(() {
      _testingConnection = true;
      _connectionStatus = 'Testing...';
    });
    HttpClient? client;
    try {
      final Uri uri = Uri.parse(raw).replace(path: '/health');
      client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final HttpClientRequest req = await client.getUrl(uri);
      final HttpClientResponse res =
          await req.close().timeout(const Duration(seconds: 6));
      final String body = await res.transform(utf8.decoder).join();
      if (!mounted) return;
      if (res.statusCode == 200) {
        final dynamic json = jsonDecode(body);
        final bool ok = json is Map && json['ok'] == true;
        setState(() {
          _connectionStatus =
              ok ? 'Connected (HTTP 200 OK)' : 'Responded (HTTP ${res.statusCode})';
        });
      } else {
        setState(() {
          _connectionStatus = 'Error: HTTP ${res.statusCode}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connectionStatus = 'Failed: $e';
      });
    } finally {
      client?.close(force: true);
      if (mounted) setState(() => _testingConnection = false);
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _showWhatsNew() {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text("What's New in v${AppConfig.appVersion}"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: AppConfig.whatsNew.map((String item) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item)),
                ],
              ),
            );
          }).toList(),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _editProfileDialog() {
    final TextEditingController nameCtrl =
        TextEditingController(text: _app.name);
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: nameCtrl,
                maxLength: 18,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Playing name',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Choose Character',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ListenableBuilder(
                listenable: _app,
                builder: (BuildContext _, Widget? _) {
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List<Widget>.generate(kAvatarPresets.length,
                        (int id) {
                      final bool selected = _app.avatarId == id;
                      return GestureDetector(
                        onTap: () => _app.setAvatarId(id),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: AvatarCircle(
                            name: _app.name,
                            seat: _app.avatarSeat,
                            size: 38,
                            avatarId: id,
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Seat Color',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ListenableBuilder(
                listenable: _app,
                builder: (BuildContext _, Widget? _) {
                  return Row(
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
                            radius: 16,
                            backgroundColor: AppColors.seat(seat),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await _app.updateName(nameCtrl.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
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
                    leading: AvatarCircle(
                      name: _app.name,
                      seat: _app.avatarSeat,
                      size: 40,
                      avatarId: _app.avatarId,
                    ),
                    title: Text(_app.name),
                    subtitle: Text(
                      '${_app.authLabel} · ${kAvatarPresets[_app.avatarId % kAvatarPresets.length].label}',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: _editProfileDialog,
                      child: const Text('Edit'),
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
            Text(
              'Updates & About',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading:
                        const _SettingIcon(icon: Icons.system_update_rounded),
                    title: Text(
                      _updates.hasUpdate
                          ? 'Update available (v${_updates.available!.version})'
                          : 'App Version & Updates',
                    ),
                    subtitle: Text(
                      'Version ${AppConfig.appVersion} · build ${AppConfig.appBuild}',
                    ),
                    trailing: _updates.hasUpdate
                        ? FilledButton(
                            onPressed: () =>
                                _showUpdateDialog(_updates.available!),
                            child: const Text('Update'),
                          )
                        : const Chip(label: Text("What's new")),
                    onTap: _handleVersionTap,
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
            if (_devUnlocked) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                'Developer · Server',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        controller: _serverCtrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Server URL',
                          hintText: 'https://ludoroom.onrender.com',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _testingConnection
                                  ? null
                                  : _testServerConnection,
                              child: Text(
                                _testingConnection
                                    ? 'Testing...'
                                    : 'Test connection',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                await _app.setServerUrl(_serverCtrl.text);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Server URL saved'),
                                  ),
                                );
                              },
                              child: const Text('Save'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () async {
                              _serverCtrl.text = AppConfig.defaultServerUrl;
                              await _app.setServerUrl(
                                AppConfig.defaultServerUrl,
                              );
                              if (!context.mounted) return;
                              setState(() => _connectionStatus = null);
                            },
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                      if (_connectionStatus != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _connectionStatus!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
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
