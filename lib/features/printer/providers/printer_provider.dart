import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../builders/receipt_builder.dart';
import '../services/printer_service.dart';
import '../utils/image_processor.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';

enum PrintStatus { idle, printing, success, error }

class PrinterProvider extends ChangeNotifier {
  PrinterService? _printerService;
  ReceiptBuilder? _builder;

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

  /// Dipanggil oleh ProxyProvider ketika ConnectionProvider berubah
  void updateConnection(ConnectionProvider connectionProvider) {
    _printerService = PrinterService(connectionProvider);
    _initBuilder(connectionProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58);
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
    }, successMsg: 'Struk berhasil dicetak');
  }

  /// Cetak teks biasa
  Future<bool> printText({
    required String text,
    PosAlign align = PosAlign.left,
    PosTextSize fontSize = PosTextSize.size1,
    bool bold = false,
    bool underline = false,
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
    }, successMsg: 'Teks berhasil dicetak');
  }

  /// Cetak gambar
  Future<bool> printImage(
    img.Image image, {
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return await _builder!.buildImagePrint(image, algorithm: algorithm);
    }, successMsg: 'Gambar berhasil dicetak');
  }

  /// Cetak barcode
  Future<bool> printBarcode({
    required String data,
    required BarcodeType type,
    String? label,
  }) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildBarcode(data: data, type: type, label: label);
    }, successMsg: 'Barcode berhasil dicetak');
  }

  /// Cetak QR Code
  Future<bool> printQrCode({required String data, String? label}) async {
    return await _executePrint(() async {
      await _ensureBuilder();
      return _builder!.buildQrCode(data: data, label: label);
    }, successMsg: 'QR Code berhasil dicetak');
  }

  /// Cetak label
  Future<bool> printLabel({
    required String title,
    String? subtitle,
    String? barcodeData,
    BarcodeType barcodeType = BarcodeType.code128,
    String? qrData,
    double? price,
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
    }, successMsg: 'Label berhasil dicetak');
  }

  /// Cetak semua halaman PDF satu per satu
  /// [renderPage] menerima nomor halaman (1-based) dan mengembalikan img.Image
  Future<bool> printPdf({
    required int totalPages,
    required Future<img.Image?> Function(int pageNumber) renderPage,
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    if (_printerService == null || !_printerService!.isConnected) {
      _setError('Printer tidak terhubung. Hubungkan printer terlebih dahulu.');
      return false;
    }

    await _ensureBuilder();

    _pdfTotalPages = totalPages;
    _pdfCurrentPage = 0;
    _setStatus(PrintStatus.printing);

    try {
      for (int i = 1; i <= totalPages; i++) {
        _pdfCurrentPage = i;
        notifyListeners();

        final image = await renderPage(i);
        if (image == null) {
          throw Exception('Gagal merender halaman $i');
        }

        final bytes = await _builder!.buildImagePrint(image, algorithm: algorithm);
        await _printerService!.print(bytes);
      }

      _pdfCurrentPage = 0;
      _pdfTotalPages = 0;
      _setSuccess('PDF ($totalPages halaman) berhasil dicetak');
      return true;
    } catch (e) {
      _pdfCurrentPage = 0;
      _pdfTotalPages = 0;
      _setError(e.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  /// Kirim raw bytes langsung
  Future<bool> printRaw(Uint8List bytes) async {
    return await _executePrint(
      () async => bytes.toList(),
      successMsg: 'Data berhasil dikirim',
    );
  }

  // ─── Internal ───────────────────────────────────────────────────────────────

  Future<bool> _executePrint(
    Future<List<int>> Function() buildFn, {
    required String successMsg,
  }) async {
    if (_printerService == null || !_printerService!.isConnected) {
      _setError('Printer tidak terhubung. Hubungkan printer terlebih dahulu.');
      return false;
    }

    _setStatus(PrintStatus.printing);

    try {
      final bytes = await buildFn();
      await _printerService!.print(bytes);
      _setSuccess(successMsg);
      return true;
    } catch (e) {
      _setError(e.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  Future<void> _ensureBuilder() async {
    if (_builder == null) {
      final width = activePrinter?.paperWidth ?? PrinterWidth.mm58;
      await _initBuilder(width);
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
