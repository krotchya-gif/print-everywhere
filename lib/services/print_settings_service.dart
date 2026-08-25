import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pengaturan cetak global (persist di SharedPreferences).
///
/// Dipakai lintas fitur:
/// - [copies]: jumlah salinan default semua jenis cetak
/// - [paperSaveMode]: kompaksi baris kosong (hemat kertas)
/// - [logoEnabled]/[logoPath]: logo struk raster di awal cetak teks
/// - [templates]: template struk {{placeholder}} untuk deep link
class PrintSettingsService extends ChangeNotifier {
  PrintSettingsService._();

  static final PrintSettingsService instance = PrintSettingsService._();

  static const _kCopies = 'ps_copies';
  static const _kPaperSave = 'ps_paper_save';
  static const _kLogoEnabled = 'ps_logo_enabled';
  static const _kLogoPath = 'ps_logo_path';
  static const _kTemplates = 'receipt_templates';

  int _copies = 1;
  bool _paperSaveMode = false;
  bool _logoEnabled = false;
  String? _logoPath;
  Map<String, String> _templates = {};
  bool _loaded = false;

  int get copies => _copies;
  bool get paperSaveMode => _paperSaveMode;
  bool get logoEnabled => _logoEnabled;
  String? get logoPath => _logoPath;

  /// Tidak bisa di-mutasi langsung — lewat [setTemplate]/[removeTemplate].
  Map<String, String> get templates => Map.unmodifiable(_templates);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _copies = prefs.getInt(_kCopies) ?? 1;
      _paperSaveMode = prefs.getBool(_kPaperSave) ?? false;
      _logoEnabled = prefs.getBool(_kLogoEnabled) ?? false;
      _logoPath = prefs.getString(_kLogoPath);
      final raw = prefs.getString(_kTemplates);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _templates = decoded.map((k, v) => MapEntry(k, v?.toString() ?? ''));
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[PrintSettings] Gagal load: $e');
    }
  }

  Future<void> setCopies(int value) async {
    _copies = value.clamp(1, 20);
    await _write((prefs) => prefs.setInt(_kCopies, _copies));
  }

  Future<void> setPaperSaveMode(bool value) async {
    _paperSaveMode = value;
    await _write((prefs) => prefs.setBool(_kPaperSave, value));
  }

  Future<void> setLogoEnabled(bool value) async {
    _logoEnabled = value;
    await _write((prefs) => prefs.setBool(_kLogoEnabled, value));
  }

  Future<void> setLogoPath(String? value) async {
    _logoPath = value;
    await _write((prefs) => value == null
        ? prefs.remove(_kLogoPath)
        : prefs.setString(_kLogoPath, value));
  }

  Future<void> setTemplate(String name, String body) async {
    _templates[name] = body;
    await _writeTemplates();
  }

  Future<void> removeTemplate(String name) async {
    _templates.remove(name);
    await _writeTemplates();
  }

  Future<void> _writeTemplates() async {
    await _write(
        (prefs) => prefs.setString(_kTemplates, jsonEncode(_templates)));
  }

  Future<void> _write(Future<Object?> Function(SharedPreferences) op) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await op(prefs);
      notifyListeners();
    } catch (e) {
      debugPrint('[PrintSettings] Gagal persist: $e');
    }
  }

  /// Khusus test: paksa reload dari prefs pada pemanggilan ensureLoaded().
  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    _copies = 1;
    _paperSaveMode = false;
    _logoEnabled = false;
    _logoPath = null;
    _templates = {};
  }
}
