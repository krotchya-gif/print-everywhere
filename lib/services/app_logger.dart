import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// File logger ringan dengan rotasi — untuk debug masalah printer di lapangan
/// (tanpa crash-reporting service; hook Sentry bisa ditambahkan belakangan).
///
/// - Lokasi: `<filesDir>/logs/app.log` (Android, via MethodChannel native)
/// - Rotasi: > [maxBytes] → app.1.log (maks 2 generasi)
/// - Semua error uncaught (Flutter & platform) ikut tercatat.
class AppLogger {
  AppLogger._();

  static const _channel =
      MethodChannel('com.printeverywhere.app/print_service');
  static const _tag = '[App]';

  static File? _file;
  static bool _initialized = false;

  /// Batas ukuran satu file log sebelum rotasi.
  static const int maxBytes = 256 * 1024;
  static const int maxGenerations = 2;

  static Future<void> init() async {
    if (_initialized) return;
    try {
      String dirPath;
      if (Platform.isAndroid) {
        final root = await _channel.invokeMethod<String>('getFilesDir');
        dirPath = '${root ?? Directory.systemTemp.path}/logs';
      } else {
        // Non-Android (test/dev): pakai temp.
        dirPath = '${Directory.systemTemp.path}/print_everywhere_logs';
      }
      final dir = Directory(dirPath);
      if (!await dir.exists()) await dir.create(recursive: true);
      _file = File('$dirPath/app.log');
      _initialized = true;
      await i('logger', 'init ok → ${_file!.path}');
    } catch (e) {
      debugPrint('$_tag Logger init gagal: $e');
    }
  }

  static Future<void> i(String tag, String message) =>
      _write('INFO ', tag, message);
  static Future<void> w(String tag, String message) =>
      _write('WARN ', tag, message);
  static Future<void> e(String tag, String message) =>
      _write('ERROR', tag, message);

  static Future<void> _write(String level, String tag, String message) async {
    debugPrint('[$tag] $message');
    final file = _file;
    if (file == null) return;
    try {
      final ts = DateTime.now().toIso8601String();
      await file.writeAsString(
        '$ts $level [$tag] $message\n',
        mode: FileMode.append,
      );
      await _rotateIfNeeded(file);
    } catch (_) {
      // Logging tidak boleh bikin crash app.
    }
  }

  static Future<void> _rotateIfNeeded(File file) async {
    final len = await file.length();
    if (len < maxBytes) return;

    final path = file.path;
    // Geser generasi lama: .2 dihapus, .1→.2, current→.1
    final oldest = File('$path.${maxGenerations - 1}');
    if (await oldest.exists()) await oldest.delete();
    for (int gen = maxGenerations - 2; gen >= 1; gen--) {
      final src = File('$path.$gen');
      if (await src.exists()) {
        await src.rename('$path.${gen + 1}');
      }
    }
    await file.rename('$path.1');
    _file = File(path);
  }

  // ── Hook global error ───────────────────────────────────────────────────────

  /// Pasang ke `FlutterError.onError`.
  static void onFlutterError(FlutterErrorDetails details) {
    FlutterError.presentError(details);
    unawaited(e('flutter', details.exception.toString()));
    if (details.stack != null) {
      unawaited(e('flutter', 'stack: ${details.stack}'));
    }
  }

  /// Pasang ke `PlatformDispatcher.instance.onError`.
  static bool onPlatformError(Object error, StackTrace stack) {
    unawaited(e('platform', '$error'));
    unawaited(e('platform', 'stack: $stack'));
    return true;
  }

  /// Pasang ke `runZonedGuarded`.
  static void onZoneError(Object error, StackTrace stack) {
    debugPrint('$_tag Uncaught zone error: $error');
    unawaited(e('zone', '$error'));
    unawaited(e('zone', 'stack: $stack'));
  }
}
