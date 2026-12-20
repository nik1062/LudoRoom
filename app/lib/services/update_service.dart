import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ludo_room/config/app_config.dart';
import 'package:ludo_room/state/app_state.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.downloadUrl,
    required this.notes,
  });

  final String version;
  final int build;
  final String downloadUrl;
  final List<String> notes;
}

class UpdateService extends ChangeNotifier {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  UpdateInfo? _available;
  bool _skipped = false;
  bool _checking = false;

  UpdateInfo? get available => _available;
  bool get checking => _checking;
  bool get hasUpdate => _available != null;
  bool get shouldPrompt => _available != null && !_skipped;

  void skipForLater() {
    _skipped = true;
    notifyListeners();
  }

  Future<void> checkForUpdates({bool force = false}) async {
    if (_checking) return;
    if (force) _skipped = false;
    _checking = true;
    notifyListeners();

    HttpClient? client;
    try {
      final Uri base = Uri.parse(AppState.instance.serverUrl);
      final Uri uri = base.replace(path: '/version');
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final HttpClientRequest req = await client.getUrl(uri);
      final HttpClientResponse res =
          await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final String body = await res.transform(utf8.decoder).join();
        final dynamic json = jsonDecode(body);
        if (json is Map<String, dynamic> && json['ok'] == true) {
          final int remoteBuild = (json['build'] as num?)?.toInt() ?? 0;
          final String remoteVersion = '${json['version'] ?? ''}';
          if (remoteBuild > AppConfig.appBuild) {
            final List<dynamic> rawNotes =
                (json['notes'] as List<dynamic>?) ?? <dynamic>[];
            _available = UpdateInfo(
              version: remoteVersion,
              build: remoteBuild,
              downloadUrl: '${json['downloadUrl'] ?? ''}',
              notes: rawNotes.map((dynamic e) => '$e').toList(),
            );
          } else {
            _available = null;
          }
        }
      }
    } catch (_) {
      // Offline or server unreachable — stay silent.
    } finally {
      client?.close(force: true);
      _checking = false;
      notifyListeners();
    }
  }
}
