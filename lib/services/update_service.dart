import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import 'app_logger.dart';

/// In-app update checker untuk distribusi sideload.
///
/// - Manifest URL dikonfigurasi di [AppConstants.updateCheckUrl]
///   (JSON: `{"versionName": "1.1.0", "url": "https://.../app.apk", ...}`).
/// - Kosong = fitur mati (default).
/// - Cek maksimal sekali per [AppConstants.updateCheckIntervalHours].
class UpdateService {
  UpdateService._();

  static const _channel =
      MethodChannel('com.printeverywhere.app/print_service');
  static const _kLastCheck = 'update_last_check_ms';
  static const _loggerTag = 'UpdateService';

  /// Cek bila sudah waktunya; tampilkan dialog bila ada versi baru.
  static Future<void> checkIfNeeded(BuildContext context) async {
    const url = AppConstants.updateCheckUrl;
    if (url.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_kLastCheck) ?? 0;
      final elapsed = DateTime.now().millisecondsSinceEpoch - last;
      if (elapsed < AppConstants.updateCheckIntervalHours * 3600 * 1000) {
        return;
      }
      await prefs.setInt(_kLastCheck, DateTime.now().millisecondsSinceEpoch);

      final manifest = await _fetchManifest(url);
      if (manifest == null) return;

      final remote = manifest['versionName']?.toString() ?? '';
      final apkUrl = manifest['url']?.toString() ?? '';
      if (remote.isEmpty || apkUrl.isEmpty) return;

      if (!isNewerVersion(remote, AppConstants.appVersion)) {
        debugPrint('[$_loggerTag] Sudah versi terbaru ($remote)');
        return;
      }

      if (!context.mounted) return;
      await _showUpdateDialog(context, remote, apkUrl);
    } catch (e) {
      await AppLogger.w(_loggerTag, 'Cek update gagal: $e');
    }
  }

  static Future<Map<String, dynamic>?> _fetchManifest(String url) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      client.close();
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (e) {
      await AppLogger.w(_loggerTag, 'Fetch manifest gagal: $e');
      return null;
    }
  }

  static Future<void> _showUpdateDialog(
    BuildContext context,
    String remote,
    String apkUrl,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembaruan tersedia'),
        content: Text(
          'Versi baru $remote tersedia.\n'
          'Versi terpasang: ${AppConstants.appVersion}\n\n'
          'Unduh dan instal APK terbaru?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('NANTI'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('UNDUH'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      try {
        await _channel.invokeMethod<bool>('openUrl', {'url': apkUrl});
      } on PlatformException catch (e) {
        await AppLogger.w(_loggerTag, 'openUrl gagal: ${e.code}');
      }
    }
  }

  /// Perbandingan versi semver sederhana ("1.10.0" > "1.9.2").
  @visibleForTesting
  static bool isNewerVersion(String remote, String local) {
    List<int> parse(String v) => v
        .split(RegExp(r'[^\d]+'))
        .where((s) => s.isNotEmpty)
        .map(int.parse)
        .toList();

    final r = parse(remote);
    final l = parse(local);
    final len = r.length > l.length ? r.length : l.length;
    for (int i = 0; i < len; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv > lv;
    }
    return false;
  }
}
