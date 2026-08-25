import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../features/connection/providers/connection_provider.dart';
import '../features/printer/providers/printer_provider.dart';
import 'background_print_service.dart';

/// Job print deep-link yang tertunda karena printer belum terhubung.
class _QueuedJob {
  final String address;
  final String type;
  final String data;
  final String charset;
  final DateTime queuedAt;

  const _QueuedJob({
    required this.address,
    required this.type,
    required this.data,
    required this.charset,
    required this.queuedAt,
  });

  Map<String, dynamic> toMap() => {
        'address': address,
        'type': type,
        'data': data,
        'charset': charset,
        'at': queuedAt.millisecondsSinceEpoch,
      };

  static _QueuedJob fromMap(Map<String, dynamic> map) => _QueuedJob(
        address: map['address'] as String? ?? '',
        type: map['type'] as String? ?? 'bluetooth',
        data: map['data'] as String? ?? '',
        charset: map['charset'] as String? ?? 'utf-8',
        queuedAt: DateTime.fromMillisecondsSinceEpoch(
          (map['at'] as num?)?.toInt() ?? 0,
        ),
      );
}

/// Koordinator print command dari native overlay dialog (System Alert).
///
/// Singleton di level app (bukan screen) agar event dari background service
/// tetap ditangani kapan pun dialog PRINT ditekan — termasuk event yang
/// di-queue native saat Flutter engine belum siap.
///
/// Bila printer belum terhubung, job TIDAK dibuang melainkan:
/// 1. Di-persist ke SharedPreferences (selamat restart app)
/// 2. Dicetak otomatis begitu koneksi berhasil (timer retry berkala)
///
/// ESC/POS building dilakukan di [PrinterProvider.printRawText] —
/// coordinator hanya routing & orchestration.
class PrintCommandCoordinator {
  static final PrintCommandCoordinator _instance =
      PrintCommandCoordinator._internal();
  factory PrintCommandCoordinator() => _instance;
  PrintCommandCoordinator._internal();

  static const _kQueueKey = 'pending_print_jobs';

  final BackgroundPrintService _bgService = BackgroundPrintService();
  GlobalKey<NavigatorState>? _navigatorKey;
  bool _initialized = false;
  final List<_QueuedJob> _queue = [];
  Timer? _retryTimer;

  /// Panggil sekali dari root widget (main.dart).
  void init({required GlobalKey<NavigatorState> navigatorKey}) {
    _navigatorKey = navigatorKey;
    if (_initialized) return;
    _initialized = true;

    _bgService.onPrintCommand = _handlePrintCommand;
    _bgService.init();
    unawaited(_loadQueue());
  }

  int get queueLength => _queue.length;

  // ─── Queue persistence ─────────────────────────────────────────────────────

  Future<void> _loadQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_kQueueKey) ?? const [];
      final now = DateTime.now();
      _queue
        ..clear()
        ..addAll(raw.map((e) {
          try {
            return _QueuedJob.fromMap(jsonDecode(e) as Map<String, dynamic>);
          } on FormatException catch (_) {
            return null;
          }
        }).whereType<_QueuedJob>())
        ..removeWhere((j) =>
            now.difference(j.queuedAt) >
            const Duration(minutes: AppConstants.deepLinkQueueMaxAgeMin));
      debugPrint('[Coordinator] Queue dimuat: ${_queue.length} job');
    } catch (e) {
      debugPrint('[Coordinator] Gagal load queue: $e');
    }
  }

  Future<void> _persistQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_queue.isEmpty) {
        await prefs.remove(_kQueueKey);
      } else {
        await prefs.setStringList(
          _kQueueKey,
          _queue.map((j) => jsonEncode(j.toMap())).toList(),
        );
      }
    } catch (e) {
      debugPrint('[Coordinator] Gagal persist queue: $e');
    }
  }

  // ─── Command handling ───────────────────────────────────────────────────────

  Future<void> _handlePrintCommand(
    String address,
    String type,
    String data,
    String charset,
  ) async {
    debugPrint(
      '[PrintCommandCoordinator] Command received: $address ($type), '
      'charset=$charset, ${data.length} chars',
    );

    final navContext = _navigatorKey?.currentContext;
    if (navContext == null || data.isEmpty) {
      debugPrint('[PrintCommandCoordinator] Skip: context null / data kosong');
      return;
    }

    final connProvider = navContext.read<ConnectionProvider>();
    final printerProvider = navContext.read<PrinterProvider>();
    final messenger = ScaffoldMessenger.maybeOf(navContext);

    // Coba reconnect dulu bila belum terhubung.
    if (!connProvider.isConnected) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Menghubungkan ke printer...')),
      );
      await connProvider.tryAutoReconnect();
    }

    // Masih gagal → antrekan, jangan buang struknya.
    if (!connProvider.isConnected) {
      await _enqueue(_QueuedJob(
        address: address,
        type: type,
        data: data,
        charset: charset,
        queuedAt: DateTime.now(),
      ));
      messenger?.showSnackBar(SnackBar(
        content: Text(
          '⏳ Printer belum terhubung — struk diantrekan '
          '(${_queue.length} antre). Akan dicetak otomatis.',
        ),
        backgroundColor: Colors.orange.shade700,
      ));
      _startRetryTimer();
      return;
    }

    await _printJob(printerProvider, messenger, address, data, charset);
  }

  Future<void> _printJob(
    PrinterProvider printerProvider,
    ScaffoldMessengerState? messenger,
    String address,
    String data,
    String charset,
  ) async {
    try {
      final ok = await printerProvider.printRawText(
        text: data,
        charset: charset,
      );

      if (ok) {
        messenger?.showSnackBar(SnackBar(
          content: Text('✅ Terkirim ke ${printerProvider.activePrinter?.name}'),
          backgroundColor: Colors.green,
        ));
      } else {
        messenger?.showSnackBar(SnackBar(
          content: Text('❌ Gagal cetak: ${printerProvider.errorMessage}'),
          backgroundColor: Colors.red,
        ));
      }
    } catch (e) {
      debugPrint('[PrintCommandCoordinator] Error: $e');
      messenger?.showSnackBar(SnackBar(
        content: Text('❌ Gagal cetak: $e'),
        backgroundColor: Colors.red,
      ));
    }
  }

  Future<void> _enqueue(_QueuedJob job) async {
    _queue.add(job);
    while (_queue.length > AppConstants.deepLinkQueueMax) {
      _queue.removeAt(0);
    }
    await _persistQueue();
  }

  // ─── Retry loop ─────────────────────────────────────────────────────────────

  void _startRetryTimer() {
    if (_retryTimer != null) return;
    _retryTimer = Timer.periodic(
      const Duration(seconds: AppConstants.deepLinkQueueRetrySec),
      (_) => unawaited(_flushQueue()),
    );
    // Juga coba segera (jangan tunggu interval pertama).
    unawaited(_flushQueue());
  }

  void _stopRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// Cetak semua job antrean berurutan bila printer sudah terhubung.
  Future<void> _flushQueue() async {
    if (_queue.isEmpty) {
      _stopRetryTimer();
      return;
    }

    final navContext = _navigatorKey?.currentContext;
    if (navContext == null) return;

    // Capture semua dependency SEBELUM await gap pertama.
    final connProvider = navContext.read<ConnectionProvider>();
    final printerProvider = navContext.read<PrinterProvider>();
    final messenger = ScaffoldMessenger.maybeOf(navContext);

    if (!connProvider.isConnected) {
      await connProvider.tryAutoReconnect();
      if (!connProvider.isConnected) return;
    }

    while (_queue.isNotEmpty && connProvider.isConnected) {
      final job = _queue.first;
      final ok = await printerProvider.printRawText(
        text: job.data,
        charset: job.charset,
      );
      if (!ok) break;

      _queue.removeAt(0);
      await _persistQueue();
      messenger?.showSnackBar(const SnackBar(
        content: Text('✅ Struk antrean terkirim'),
        backgroundColor: Colors.green,
      ));
    }

    if (_queue.isEmpty) {
      _stopRetryTimer();
      debugPrint('[PrintCommandCoordinator] Queue kosong — retry berhenti');
    }
  }

  /// Dipanggil saat app resume / koneksi berubah — peluang flush antrean.
  void notifyConnectionChanged() {
    if (_queue.isNotEmpty) {
      _startRetryTimer();
    }
  }

  @visibleForTesting
  List<DateTime> get queuedTimesForTest =>
      _queue.map((j) => j.queuedAt).toList();
}
