import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../builders/receipt_builder.dart';
import '../services/printer_service.dart';
import '../utils/image_processor.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../../services/print_history_service.dart';
import '../../../services/print_settings_service.dart';
import '../../../core/constants/app_constants.dart';

enum PrintStatus { idle, printing, success, error }

class PrinterProvider extends ChangeNotifier {
  PrinterService? _printerService;
  ReceiptBuilder? _builder;
  PrinterWidth? _builderPaperWidth;

  PrintStatus _status = PrintStatus.idle;
  String _errorMessage = '';
  String _successMessage = '';

  // ─── PDF Progress ────────────────────────────────────────────────────────────
  int _pdfCurrentPage = 0;
  int _pdfTotalPages = 0;

  PrintStatus get status => _status;
  String get errorMessage => _errorMessage;
  String get successMessage => _successMessage;
  bool get isPrinting => _status == PrintStatus.printing;
  int get pdfCurrentPage => _pdfCurrentPage;
  int get pdfTotalPages => _pdfTotalPages;
  bool get isPdfPrinting => isPrinting && _pdfTotalPages > 0;

  PrinterDevice? get activePrinter => _printerService?.activePrinter;
  bool get isConnected => _printerService?.isConnected ?? false;

  /// Dipanggil oleh ProxyProvider ketika ConnectionProvider berubah.
  /// Builder di-init sekali & hanya di-refresh saat paper width berubah
  /// (CapabilityProfile.load() async — jangan diulang tiap notifikasi).
  void updateConnection(ConnectionProvider connectionProvider) {
    _printerService = PrinterService(connectionProvider);
    final width =
        connectionProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    if (_builder == null || _builderPaperWidth != width) {
      _builderPaperWidth = width;
      _initBuilder(width);
    }
    notifyListeners();
  }

  Future<void> _initBuilder(PrinterWidth width) async {
    _builder = ReceiptBuilder(paperWidth: width);
    await _builder!.init();
  }

  ReceiptBuilder get builder {
    _builder ??= ReceiptBuilder();
    return _builder!;
  }

  // ─── Print Methods ──────────────────────────────────────────────────────────

  /// Cetak struk belanja
  Future<bool> printReceipt({
    required String storeName,
    String? address,
    String? phone,
    required List<ReceiptItem> items,
    required double total,
    double tax = 0,
    double discount = 0,
    String? footer,
    String? cashierName,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      final bytes = _builder!.buildTextReceipt(
        storeName: storeName,
        address: address,
        phone: phone,
        items: items,
        total: total,
        tax: tax,
        discount: discount,
        footer: footer,
        cashierName: cashierName,
      );
      return bytes;
    }, successMsg: 'Struk berhasil dicetak', kind: 'Struk', copies: copies);
  }

  /// Cetak teks biasa
  Future<bool> printText({
    required String text,
    PosAlign align = PosAlign.left,
    PosTextSize fontSize = PosTextSize.size1,
    bool bold = false,
    bool underline = false,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildPlainText(
        text: text,
        align: align,
        fontSize: fontSize,
        bold: bold,
        underline: underline,
      );
    },
        successMsg: 'Teks berhasil dicetak',
        kind: 'Teks',
        preview: text,
        copies: copies);
  }

  /// Cetak gambar
  Future<bool> printImage(
    img.Image image, {
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return await _builder!.buildImagePrint(image, algorithm: algorithm);
    }, successMsg: 'Gambar berhasil dicetak', kind: 'Gambar', copies: copies);
  }

  /// Cetak barcode
  Future<bool> printBarcode({
    required String data,
    required BarcodeType type,
    String? label,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildBarcode(data: data, type: type, label: label);
    },
        successMsg: 'Barcode berhasil dicetak',
        kind: 'Label',
        preview: data,
        copies: copies);
  }

  /// Cetak QR Code
  Future<bool> printQrCode({
    required String data,
    String? label,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildQrCode(data: data, label: label);
    },
        successMsg: 'QR Code berhasil dicetak',
        kind: 'QR',
        preview: data,
        copies: copies);
  }

  /// Cetak label
  Future<bool> printLabel({
    required String title,
    String? subtitle,
    String? barcodeData,
    BarcodeType barcodeType = BarcodeType.code128,
    String? qrData,
    double? price,
    int? copies,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildLabel(
        title: title,
        subtitle: subtitle,
        barcodeData: barcodeData,
        barcodeType: barcodeType,
        qrData: qrData,
        price: price,
      );
    },
        successMsg: 'Label berhasil dicetak',
        kind: 'Label',
        preview: title,
        copies: copies);
  }

  /// Cetak semua halaman PDF satu per satu
  /// [renderPage] menerima nomor halaman (1-based) dan mengembalikan img.Image
  Future<bool> printPdf({
    required int totalPages,
    required Future<img.Image?> Function(int pageNumber) renderPage,
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
    int? copies,
  }) async {
    final effectiveCopies =
        (copies ?? PrintSettingsService.instance.copies).clamp(1, 20);
    if (_printerService == null || !_printerService!.isConnected) {
      _setError('Printer tidak terhubung. Hubungkan printer terlebih dahulu.');
      return false;
    }

    await _ensureBuilder();

    _pdfTotalPages = totalPages;
    _pdfCurrentPage = 0;
    _setStatus(PrintStatus.printing);

    try {
      for (int copy = 1; copy <= effectiveCopies; copy++) {
        for (int i = 1; i <= totalPages; i++) {
          _pdfCurrentPage = i;
          notifyListeners();

          final image = await renderPage(i);
          if (image == null) {
            throw Exception('Gagal merender halaman $i');
          }

          final bytes =
              await _builder!.buildImagePrint(image, algorithm: algorithm);
          await _printerService!
              .print(bytes, onProgress: (_, __) => notifyListeners());
        }
      }

      _pdfCurrentPage = 0;
      _pdfTotalPages = 0;
      _setSuccess('PDF ($totalPages halaman) berhasil dicetak');
      unawaited(_recordHistory(
        kind: 'PDF',
        title:
            '$totalPages halaman${effectiveCopies > 1 ? " ×$effectiveCopies" : ""}',
        bytesLength: 0,
        success: true,
      ));
      return true;
    } catch (e) {
      _pdfCurrentPage = 0;
      _pdfTotalPages = 0;
      _setError(e.toString().replaceFirst('Exception: ', ''));
      unawaited(_recordHistory(
        kind: 'PDF',
        title: '$totalPages halaman',
        bytesLength: 0,
        success: false,
      ));
      return false;
    }
  }

  /// Kirim raw bytes langsung
  Future<bool> printRaw(
    Uint8List bytes, {
    int? copies,
    void Function(int sent, int total)? onProgress,
  }) async {
    return await _executePrint(
      () async => bytes.toList(),
      successMsg: 'Data berhasil dikirim',
      kind: 'Raw',
      copies: copies,
      onProgress: onProgress,
    );
  }

  /// Cetak teks struk dari deep link / sumber eksternal:
  /// charset-aware, multi-copy, dengan progress pengiriman nyata.
  ///
  /// Inilah satu-satunya tempat ESC/POS building untuk deep link —
  /// dialog popup maupun coordinator cukup memanggil method ini.
  Future<bool> printRawText({
    required String text,
    String charset = 'utf-8',
    int? copies,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (_printerService == null || !_printerService!.isConnected) {
      _setError('Printer tidak terhubung. Hubungkan printer terlebih dahulu.');
      return false;
    }
    await _ensureBuilder();

    final width =
        _printerService?.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final bytes = ReceiptBuilder.buildRawText(
      text,
      paperWidth: width,
      charset: charset,
    );

    return await _executePrint(
      () async => bytes,
      successMsg: 'Struk berhasil dicetak',
      kind: 'DeepLink',
      preview: text,
      copies: copies,
      onProgress: onProgress,
      prebuiltBytesLength: bytes.length,
    );
  }

  // ─── Internal ───────────────────────────────────────────────────────────────

  Future<bool> _executePrint(
    Future<List<int>> Function() buildFn, {
    required String successMsg,
    String kind = 'Raw',
    String? preview,
    int? copies,
    void Function(int sent, int total)? onProgress,
    int? prebuiltBytesLength,
  }) async {
    // Jumlah salinan efektif: parameter eksplisit menang; fallback ke settings global.
    final effectiveCopies =
        (copies ?? PrintSettingsService.instance.copies).clamp(1, 20);
    if (_printerService == null || !_printerService!.isConnected) {
      _setError('Printer tidak terhubung. Hubungkan printer terlebih dahulu.');
      return false;
    }

    _setStatus(PrintStatus.printing);

    try {
      var bytes = await buildFn();
      // Logo struk raster untuk jenis cetak teks (opsional).
      if (_textKindsWithLogo.contains(kind)) {
        final logo = await _loadLogoPrefix();
        if (logo != null) bytes = [...logo, ...bytes];
      }
      final totalBytes =
          (prebuiltBytesLength ?? bytes.length) * effectiveCopies;
      await _printerService!.print(
        bytes,
        copies: effectiveCopies,
        onProgress: onProgress,
      );
      _setSuccess(successMsg);
      unawaited(_recordHistory(
        kind: kind,
        title: preview ?? successMsg,
        bytesLength: totalBytes,
        success: true,
      ));
      return true;
    } catch (e) {
      _setError(e.toString().replaceFirst('Exception: ', ''));
      unawaited(_recordHistory(
        kind: kind,
        title: preview ?? successMsg,
        bytesLength: 0,
        success: false,
      ));
      return false;
    }
  }

  /// Jenis cetak berbasis teks yang bisa diberi logo raster di awal.
  static const _textKindsWithLogo = {'Struk', 'DeepLink', 'Teks'};

  /// Muat & konversi logo tersimpan ke bytes raster ESC/POS.
  /// Return null bila fitur mati / file hilang / gagal decode (tidak fatal).
  Future<List<int>?> _loadLogoPrefix() async {
    final settings = PrintSettingsService.instance;
    if (!settings.logoEnabled || settings.logoPath == null) return null;

    try {
      final file = File(settings.logoPath!);
      if (!await file.exists()) return null;

      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) return null;

      final width = activePrinter?.paperWidth ?? PrinterWidth.mm58;
      final widthPx = width == PrinterWidth.mm80
          ? AppConstants.paperWidth80Px
          : AppConstants.paperWidth58Px;
      return ReceiptBuilder.buildRasterLogo(decoded, widthPx);
    } catch (e) {
      debugPrint('[PrinterProvider] Gagal memuat logo: $e');
      return null;
    }
  }

  Future<void> _recordHistory({
    required String kind,
    required String title,
    required int bytesLength,
    required bool success,
  }) async {
    try {
      await PrintHistoryService.instance.add(PrintHistoryEntry(
        time: DateTime.now(),
        kind: kind,
        title: title.length > 60 ? '${title.substring(0, 60)}…' : title,
        bytesLength: bytesLength,
        printerName: activePrinter?.name ?? '',
        success: success,
      ));
    } catch (e) {
      debugPrint('[PrinterProvider] Gagal mencatat riwayat: $e');
    }
  }

  Future<void> _ensureBuilder() async {
    if (_builder == null) {
      await _initBuilder(_builderPaperWidth ?? PrinterWidth.mm58);
      _builderPaperWidth ??= PrinterWidth.mm58;
    }
  }

  void _setStatus(PrintStatus status) {
    _status = status;
    _errorMessage = '';
    _successMessage = '';
    notifyListeners();
  }

  void _setSuccess(String message) {
    _status = PrintStatus.success;
    _successMessage = message;
    _errorMessage = '';
    notifyListeners();
  }

  void _setError(String message) {
    _status = PrintStatus.error;
    _errorMessage = message;
    _successMessage = '';
    notifyListeners();
  }

  void resetStatus() {
    _status = PrintStatus.idle;
    _errorMessage = '';
    _successMessage = '';
    notifyListeners();
  }
}
