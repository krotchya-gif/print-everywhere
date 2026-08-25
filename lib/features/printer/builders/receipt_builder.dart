import 'dart:convert';
import 'dart:typed_data';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/foundation.dart';
import '../../../core/constants/app_constants.dart';
import '../../../services/print_settings_service.dart';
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
      PosColumn(
          text: dateStr,
          width: 6,
          styles: const PosStyles(align: PosAlign.right)),
    ]);

    if (cashierName != null && cashierName.isNotEmpty) {
      bytes += _generator.row([
        PosColumn(text: 'Kasir', width: 6),
        PosColumn(
            text: cashierName,
            width: 6,
            styles: const PosStyles(align: PosAlign.right)),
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
    final subtotalAmount =
        items.fold<double>(0, (sum, item) => sum + item.subtotal);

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
        styles: const PosStyles(
            bold: true, height: PosTextSize.size2, width: PosTextSize.size1),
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

    final printWidthPx = paperWidth == PrinterWidth.mm58
        ? AppConstants.paperWidth58Px
        : AppConstants.paperWidth80Px;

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
      bytes +=
          _generator.qrcode(qrData, size: QRSize.size4, align: PosAlign.center);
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

  /// Charset ESC/POS yang didukung oleh [buildRawText].
  static const supportedCharsets = {'utf-8', 'cp437', 'cp850', 'gbk'};

  /// Build raw text dari KasirToko untuk print langsung ke thermal printer.
  ///
  /// Encoding ditentukan lewat parameter [charset]:
  /// - `utf-8` (default): UTF-8 asli, didukung kebanyakan printer ESC/POS modern.
  /// - `cp437` / `cp850`: single-byte code page via `ESC t n` + tabel mapping.
  /// - `gbk`: mode double-byte Cina via `FS &`; hanya ASCII yang ter-mapping
  ///   penuh — karakter lain diganti `?` (butuh tabel GBK lengkap untuk penuh).
  ///
  /// Karakter yang tidak ada di charset terpilih diganti `?` (bukan byte acak).
  static List<int> buildRawText(
    String text, {
    required PrinterWidth paperWidth,
    String charset = 'utf-8',
  }) {
    final resolved = _resolveCharset(charset);

    // Mode hemat kertas: baris kosong beruntun dipangkas satu.
    final effectiveText = PrintSettingsService.instance.paperSaveMode
        ? text.replaceAll(RegExp(r'\n{2,}'), '\n')
        : text;

    final bytes = <int>[];

    // Initialize printer
    bytes.addAll([0x1B, 0x40]); // ESC @ - Reset printer

    switch (resolved) {
      case 'gbk':
        // FS & = aktifkan mode GBK double-byte (bukan UTF-8!).
        bytes.addAll([0x1C, 0x26]);
        bytes.addAll(_encodeGbk(effectiveText));
        break;
      case 'cp437':
        bytes.addAll([0x1B, 0x74, 0x00]); // ESC t 0 - Code page CP437
        bytes.addAll(_encodeSingleByte(effectiveText, _cp437ReverseMap()));
        break;
      case 'cp850':
        bytes.addAll([0x1B, 0x74, 0x02]); // ESC t 2 - Code page CP850
        bytes.addAll(_encodeSingleByte(effectiveText, _cp850ReverseMap()));
        break;
      case 'utf-8':
      default:
        bytes.addAll(utf8.encode(effectiveText));
        break;
    }

    // Feed dan cut (hemat kertas → feed minimal)
    final feeds =
        List.filled(PrintSettingsService.instance.paperSaveMode ? 1 : 3, 0x0A);
    bytes.addAll(feeds); // Line feeds
    bytes.addAll([0x1D, 0x56, 0x00]); // GS V 0 - Cut paper

    return bytes;
  }

  /// Bangun bitmap raster logo ESC/POS (`GS v 0`) dari gambar sumber.
  ///
  /// Gambar di-resize ke [printWidthPx], grayscale + threshold hitam-putih,
  /// lalu dikemas sebagai raster 1-bit per piksel (MSB-first per byte).
  /// Didukung hampir semua printer thermal modern; lebih portabel dibanding
  /// NV bitmap flash storage.
  static Uint8List buildRasterLogo(
    img.Image source,
    int printWidthPx,
  ) {
    var image = ImageProcessor.resizeToWidth(source, printWidthPx);
    image = img.grayscale(image);

    final w = image.width;
    final h = image.height;
    final rowBytes = (w + 7) ~/ 8;
    final out = BytesBuilder();

    // Header: GS v 0 m xL xH yL yH data
    out.addByte(0x1D);
    out.addByte(0x76);
    out.addByte(0x30);
    out.addByte(0);
    out.addByte(rowBytes & 0xFF); // xL
    out.addByte((rowBytes >> 8) & 0xFF); // xH
    out.addByte(h & 0xFF); // yL
    out.addByte((h >> 8) & 0xFF); // yH

    for (int y = 0; y < h; y++) {
      final row = Uint8List(rowBytes);
      for (int x = 0; x < w; x++) {
        if (image.getPixel(x, y).r < 128) {
          row[x >> 3] |= 0x80 >> (x & 7);
        }
      }
      out.add(row);
    }
    return out.toBytes();
  }

  /// Validasi nilai charset; tidak dikenal → fallback `utf-8` + log warning.
  static String _resolveCharset(String charset) {
    final normalized = charset.trim().toLowerCase();
    if (supportedCharsets.contains(normalized)) return normalized;
    debugPrint(
      '[ReceiptBuilder] Charset "$charset" tidak dikenal, fallback ke utf-8',
    );
    return 'utf-8';
  }

  /// Encode teks ke single-byte code page ([reverseMap]: codepoint → byte).
  /// ASCII (< 0x80) lolos langsung; sisanya lookup tabel, tak ada → `?`.
  static List<int> _encodeSingleByte(
    String text,
    Map<int, int> reverseMap,
  ) {
    final out = BytesBuilder(copy: false);
    for (final codeUnit in text.codeUnits) {
      if (codeUnit < 0x80) {
        out.addByte(codeUnit);
      } else {
        out.addByte(reverseMap[codeUnit] ?? 0x3F); // '?' bila tak ter-mapping
      }
    }
    return out.takeBytes();
  }

  /// Encode teks untuk mode GBK (`FS &` sudah dikirim sebelumnya).
  ///
  /// Catatan: encoder GBK penuh butuh ~24k entri tabel Unicode→GBK.
  /// ASCII lolos langsung (valid di GBK); karakter lain diganti `?`.
  /// Untuk konten CJK non-ASCII gunakan printer dengan dukungan UTF-8.
  static List<int> _encodeGbk(String text) {
    final out = BytesBuilder(copy: false);
    for (final codeUnit in text.codeUnits) {
      if (codeUnit >= 0x20 && codeUnit < 0x7F) {
        out.addByte(codeUnit);
      } else if (codeUnit == 0x0A) {
        out.addByte(0x0A);
      } else {
        out.addByte(0x3F); // '?'
      }
    }
    return out.takeBytes();
  }

  // ─── Tabel konversi code page (byte 0x80–0xFF → Unicode) ────────────────────

  static Map<int, int>? _cp437Map;

  /// Reverse map CP437: Unicode codepoint → byte 0x80–0xFF.
  static Map<int, int> _cp437ReverseMap() =>
      _cp437Map ??= _buildReverseMap(_cp437HighHalf);

  static Map<int, int>? _cp850Map;

  /// Reverse map CP850: Unicode codepoint → byte 0x80–0xFF.
  static Map<int, int> _cp850ReverseMap() =>
      _cp850Map ??= _buildReverseMap(_cp850HighHalf);

  static Map<int, int> _buildReverseMap(List<int> highHalf) {
    final map = <int, int>{};
    for (var i = 0; i < highHalf.length; i++) {
      map.putIfAbsent(highHalf[i], () => 0x80 + i);
    }
    return map;
  }

  /// CP437 byte 0x80–0xFF → Unicode (IBM PC US).
  static const List<int> _cp437HighHalf = [
    0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7, //
    0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5, //
    0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9, //
    0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192, //
    0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA, //
    0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB, //
    0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556, //
    0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510, //
    0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F, //
    0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567, //
    0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B, //
    0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580, //
    0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4, //
    0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229, //
    0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248, //
    0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0, //
  ];

  /// CP850 byte 0x80–0xFF → Unicode (Latin-1 + Latin-5, Eropa Barat).
  static const List<int> _cp850HighHalf = [
    0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7, //
    0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5, //
    0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9, //
    0x00FF, 0x00D6, 0x00DC, 0x00F8, 0x00A3, 0x00D8, 0x00D7, 0x0192, //
    0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA, //
    0x00BF, 0x00AE, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB, //
    0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x00C1, 0x00C2, 0x00C0, //
    0x00A9, 0x2563, 0x2551, 0x2557, 0x255D, 0x00A2, 0x00A5, 0x2510, //
    0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x00C3, 0x00E3, //
    0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x00A4, //
    0x00F0, 0x00D0, 0x00CA, 0x00CB, 0x00C8, 0x0131, 0x00CD, 0x00CE, //
    0x00CF, 0x2518, 0x250C, 0x2588, 0x2584, 0x00A6, 0x00CC, 0x2580, //
    0x00D3, 0x00DF, 0x00D4, 0x00D2, 0x00F5, 0x00D5, 0x00B5, 0x00FE, //
    0x00DE, 0x00DA, 0x00DB, 0x00D9, 0x00FD, 0x00DD, 0x00AF, 0x00B4, //
    0x00B1, 0x2017, 0x00BE, 0x00B6, 0x00A7, 0x00F7, 0x00B8, 0x00B0, //
    0x00A8, 0x00B7, 0x00B9, 0x00B3, 0x00B2, 0x25A0, 0x00A0, //
  ];
}
