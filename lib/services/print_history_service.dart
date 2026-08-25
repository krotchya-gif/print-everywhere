import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';

/// Satu entri riwayat cetak.
class PrintHistoryEntry {
  final DateTime time;
  final String
      kind; // Struk / Teks / Gambar / PDF / Label / QR / Raw / DeepLink
  final String title; // ringkasan singkat isi
  final int bytesLength;
  final String printerName;
  final bool success;

  const PrintHistoryEntry({
    required this.time,
    required this.kind,
    required this.title,
    required this.bytesLength,
    required this.printerName,
    required this.success,
  });

  Map<String, dynamic> toMap() => {
        'time': time.millisecondsSinceEpoch,
        'kind': kind,
        'title': title,
        'bytes': bytesLength,
        'printer': printerName,
        'ok': success,
      };

  factory PrintHistoryEntry.fromMap(Map<String, dynamic> map) =>
      PrintHistoryEntry(
        time: DateTime.fromMillisecondsSinceEpoch(
          (map['time'] as num?)?.toInt() ?? 0,
        ),
        kind: map['kind'] as String? ?? 'Print',
        title: map['title'] as String? ?? '',
        bytesLength: (map['bytes'] as num?)?.toInt() ?? 0,
        printerName: map['printer'] as String? ?? '',
        success: map['ok'] as bool? ?? false,
      );
}

/// Riwayat print berbasis SharedPreferences (JSON list, dibatasi
/// [AppConstants.historyMaxEntries] entri terbaru).
///
/// ChangeNotifier agar layar riwayat bisa listen tanpa provider global baru.
class PrintHistoryService extends ChangeNotifier {
  PrintHistoryService._();

  static final PrintHistoryService instance = PrintHistoryService._();

  static const _kKey = 'print_history';

  final List<PrintHistoryEntry> _entries = [];
  bool _loaded = false;

  List<PrintHistoryEntry> get entries => List.unmodifiable(_entries);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_kKey) ?? const [];
      _entries
        ..clear()
        ..addAll(list.map((e) {
          try {
            return PrintHistoryEntry.fromMap(
              jsonDecode(e) as Map<String, dynamic>,
            );
          } on FormatException catch (_) {
            return null;
          }
        }).whereType<PrintHistoryEntry>());
      notifyListeners();
    } catch (e) {
      debugPrint('[PrintHistory] Gagal load: $e');
    }
  }

  Future<void> add(PrintHistoryEntry entry) async {
    await ensureLoaded();
    _entries.insert(0, entry);
    if (_entries.length > AppConstants.historyMaxEntries) {
      _entries.removeRange(AppConstants.historyMaxEntries, _entries.length);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> clear() async {
    _entries.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kKey);
    } catch (e) {
      debugPrint('[PrintHistory] Gagal clear: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _kKey,
        _entries.map((e) => jsonEncode(e.toMap())).toList(),
      );
    } catch (e) {
      debugPrint('[PrintHistory] Gagal persist: $e');
    }
  }

  /// Khusus test: kosongkan cache & paksa reload.
  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _entries.clear();
  }
}
