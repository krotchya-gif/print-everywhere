import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import '../../connection/models/printer_device.dart';
import '../utils/image_processor.dart';

/// Item struk belanja
class ReceiptItem {
  final String name;
  final int qty;
  final double price;

  ReceiptItem({required this.name, required this.qty, required this.price});

  double get subtotal => qty * price;
}

/// Builder ESC/POS untuk semua jenis konten cetak
class ReceiptBuilder {
  late Generator _generator;
  final PrinterWidth paperWidth;

  ReceiptBuilder({this.paperWidth = PrinterWidth.mm58});

  PaperSize get _paperSize =>
      paperWidth == PrinterWidth.mm58 ? PaperSize.mm58 : PaperSize.mm80;

  /// Inisialisasi generator ESC/POS
  Future<void> init() async {
    final profile = await CapabilityProfile.load();
    _generator = Generator(_paperSize, profile);
  }

  // ─── Receipt / Struk ────────────────────────────────────────────────────────

  /// Build struk belanja lengkap
  List<int> buildTextReceipt({
    required String storeName,
    String? address,
    String? phone,
    required List<ReceiptItem> items,
    required double total,
    double tax = 0,
    double discount = 0,
    String? footer,
    String? cashierName,
    DateTime? dateTime,
  }) {
    List<int> bytes = [];

    // Header
    bytes += _generator.text(
      storeName,
      styles: const PosStyles(
        align: PosAlign.center,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
        bold: true,
      ),
    );

    if (address != null && address.isNotEmpty) {
      bytes += _generator.text(
        address,
        styles: const PosStyles(align: PosAlign.center),
      );
    }

    if (phone != null && phone.isNotEmpty) {
      bytes += _generator.text(
        'Telp: $phone',
        styles: const PosStyles(align: PosAlign.center),
      );
    }

    bytes += _generator.hr();

    // Tanggal & Kasir
    final now = dateTime ?? DateTime.now();
    final dateStr = '${now.day.toString().padLeft(2, '0')}/'
        '${now.month.toString().padLeft(2, '0')}/'
        '${now.year} '
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';

    bytes += _generator.row([
      PosColumn(text: 'Tanggal', width: 6),
      PosColumn(text: dateStr, width: 6, styles: const PosStyles(align: PosAlign.right)),
    ]);

    if (cashierName != null && cashierName.isNotEmpty) {
      bytes += _generator.row([
        PosColumn(text: 'Kasir', width: 6),
        PosColumn(text: cashierName, width: 6, styles: const PosStyles(align: PosAlign.right)),
      ]);
    }

    bytes += _generator.hr();

    // Items
    bytes += _generator.text(
      'ITEM',
      styles: const PosStyles(bold: true),
    );

    for (final item in items) {
      // Nama item (bisa panjang)
      bytes += _generator.text(item.name);
      bytes += _generator.row([
        PosColumn(
          text: '  ${item.qty} x ${_formatCurrency(item.price)}',
          width: 8,
        ),
        PosColumn(
          text: _formatCurrency(item.subtotal),
          width: 4,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]);
    }

    bytes += _generator.hr();

    // Subtotal
    final subtotalAmount = items.fold<double>(0, (sum, item) => sum + item.subtotal);

    if (discount > 0 || tax > 0) {
      bytes += _generator.row([
        PosColumn(text: 'Subtotal', width: 6),
        PosColumn(
          text: _formatCurrency(subtotalAmount),
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]);
    }

    if (discount > 0) {
      bytes += _generator.row([
        PosColumn(text: 'Diskon', width: 6),
        PosColumn(
          text: '-${_formatCurrency(discount)}',
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]);
    }

    if (tax > 0) {
      bytes += _generator.row([
        PosColumn(text: 'Pajak', width: 6),
        PosColumn(
          text: _formatCurrency(tax),
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]);
    }

    bytes += _generator.hr(ch: '=');

    // Total
    bytes += _generator.row([
      PosColumn(
        text: 'TOTAL',
        width: 6,
        styles: const PosStyles(bold: true, height: PosTextSize.size2, width: PosTextSize.size1),
      ),
      PosColumn(
        text: _formatCurrency(total),
        width: 6,
        styles: const PosStyles(
          bold: true,
          align: PosAlign.right,
          height: PosTextSize.size2,
          width: PosTextSize.size1,
        ),
      ),
    ]);

    bytes += _generator.hr();

    // Footer
    final footerText = footer ?? 'Terima kasih!';
    bytes += _generator.text(
      footerText,
      styles: const PosStyles(align: PosAlign.center, bold: true),
    );

    bytes += _generator.feed(2);
    bytes += _generator.cut();

    return bytes;
  }

  // ─── Teks Biasa ─────────────────────────────────────────────────────────────

  /// Build cetak teks biasa dengan format pilihan
  List<int> buildPlainText({
    required String text,
    PosAlign align = PosAlign.left,
    PosTextSize fontSize = PosTextSize.size1,
    bool bold = false,
    bool underline = false,
    bool addCut = true,
  }) {
    List<int> bytes = [];

    bytes += _generator.text(
      text,
      styles: PosStyles(
        align: align,
        height: fontSize,
        width: fontSize,
        bold: bold,
        underline: underline,
      ),
    );

    bytes += _generator.feed(2);
    if (addCut) bytes += _generator.cut();

    return bytes;
  }

  // ─── Gambar / Logo ──────────────────────────────────────────────────────────

  /// Build cetak gambar dari img.Image.
  /// [algorithm] menentukan algoritma dithering yang digunakan.
  Future<List<int>> buildImagePrint(
    img.Image image, {
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    List<int> bytes = [];

    final printWidthPx = paperWidth == PrinterWidth.mm58 ? 384 : 576;

    // Proses lengkap: resize → grayscale → kontras → sharpen → dithering
    // ImageProcessor memastikan lebar divisible by 8 (wajib esc_pos_utils_plus)
    final processed = await ImageProcessor.processForPrint(
      source: image,
      printWidthPx: printWidthPx,
      algorithm: algorithm,
    );

    bytes += _generator.imageRaster(processed);
    bytes += _generator.feed(2);
    bytes += _generator.cut();

    return bytes;
  }

  // ─── Barcode ────────────────────────────────────────────────────────────────

  /// Build cetak barcode Code128 atau EAN13
  List<int> buildBarcode({
    required String data,
    required BarcodeType type,
    String? label,
    PosAlign align = PosAlign.center,
  }) {
    List<int> bytes = [];

    if (label != null && label.isNotEmpty) {
      bytes += _generator.text(
        label,
        styles: PosStyles(align: align, bold: true),
      );
      bytes += _generator.feed(1);
    }

    bytes += _generator.barcode(
      _buildBarcode(type, data),
      align: align,
    );

    bytes += _generator.feed(2);
    bytes += _generator.cut();

    return bytes;
  }

  // ─── QR Code ────────────────────────────────────────────────────────────────

  /// Build cetak QR Code
  List<int> buildQrCode({
    required String data,
    String? label,
    QRSize size = QRSize.size6,
    PosAlign align = PosAlign.center,
  }) {
    List<int> bytes = [];

    if (label != null && label.isNotEmpty) {
      bytes += _generator.text(
        label,
        styles: PosStyles(align: align, bold: true),
      );
      bytes += _generator.feed(1);
    }

    bytes += _generator.qrcode(data, size: size, align: align);

    bytes += _generator.feed(2);
    bytes += _generator.cut();

    return bytes;
  }

  // ─── Label ──────────────────────────────────────────────────────────────────

  /// Build label dengan kombinasi teks + barcode/QR
  List<int> buildLabel({
    required String title,
    String? subtitle,
    String? barcodeData,
    BarcodeType barcodeType = BarcodeType.code128,
    String? qrData,
    double? price,
  }) {
    List<int> bytes = [];

    // Judul label (besar)
    bytes += _generator.text(
      title,
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
      ),
    );

    if (subtitle != null && subtitle.isNotEmpty) {
      bytes += _generator.text(
        subtitle,
        styles: const PosStyles(align: PosAlign.center),
      );
    }

    if (price != null) {
      bytes += _generator.text(
        _formatCurrency(price),
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
        ),
      );
    }

    bytes += _generator.feed(1);

    if (barcodeData != null && barcodeData.isNotEmpty) {
      bytes += _generator.barcode(
        _buildBarcode(barcodeType, barcodeData),
        align: PosAlign.center,
      );
    }

    if (qrData != null && qrData.isNotEmpty) {
      bytes += _generator.qrcode(qrData, size: QRSize.size4, align: PosAlign.center);
    }

    bytes += _generator.feed(2);
    bytes += _generator.cut();

    return bytes;
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  Barcode _buildBarcode(BarcodeType type, String data) {
    final chars = data.split('');
    if (type == BarcodeType.ean13) return Barcode.ean13(chars);
    if (type == BarcodeType.ean8) return Barcode.ean8(chars);
    if (type == BarcodeType.code39) return Barcode.code39(chars);
    if (type == BarcodeType.upcA) return Barcode.upcA(chars);
    // Default: Code128
    return Barcode.code128(chars);
  }

  String _formatCurrency(double amount) {
    final formatted = amount.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => '.',
        );
    return 'Rp $formatted';
  }

  // ─── Static Helpers untuk Deep Link (KasirToko Integration) ─────────────────

  /// Build raw text dari KasirToko untuk print langsung ke thermal printer
  /// Format teks dari KasirToko sudah dalam format ESC/POS compatible (plain text)
  static List<int> buildRawText(
    String text, {
    required PrinterWidth paperWidth,
  }) {
    List<int> bytes = [];
    
    // Note: CapabilityProfile.load() adalah async, tapi kita butuh sync method
    // Untuk kasus ini, kita akan kirim text sebagai UTF-8 bytes dengan commands ESC/POS basic
    
    // Initialize printer
    bytes.addAll([0x1B, 0x40]); // ESC @ - Reset printer
    
    // Set UTF-8 encoding
    bytes.addAll([0x1C, 0x26]); // FS & - Enable UTF-8 (Chinese mode)
    bytes.addAll([0x1B, 0x74, 0x00]); // ESC t 0 - Code page (default)
    
    // Convert text to bytes (UTF-8)
    bytes.addAll(text.codeUnits);
    
    // Feed dan cut
    bytes.addAll([0x0A, 0x0A, 0x0A]); // Line feeds
    bytes.addAll([0x1D, 0x56, 0x00]); // GS V 0 - Cut paper
    
    return bytes;
  }
}
