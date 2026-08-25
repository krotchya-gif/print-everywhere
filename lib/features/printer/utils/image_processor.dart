import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../../../core/constants/app_constants.dart';

/// Algoritma dithering yang tersedia untuk konversi gambar ke bitmap B&W
enum DitheringAlgorithm {
  /// Floyd-Steinberg - Error diffusion klasik, terbaik untuk foto
  floydSteinberg,

  /// Simple threshold - Tanpa dithering, langsung hitam/putih
  blackAndWhite,

  /// Bayer Matrix - Ordered dithering dengan pola dot
  bayerMatrix,

  /// Sketch - Edge detection + threshold untuk efek gambar tangan
  sketch,

  /// Atkinson - Error diffusion Apple Mac, garis lebih tajam
  atkinson,

  /// Burkes - Variasi Floyd-Steinberg dengan distribusi error berbeda
  burkes,

  /// Sierra - Error diffusion dengan radius lebih lebar
  sierra,

  /// Jarvis-Judice-Ninke - Error diffusion terbaik untuk teks struk
  jarvisJudiceNinke,

  /// Stucki - Alternatif JJN, grain lebih halus untuk logo
  stucki,
}

/// Satu titik distribusi error dalam kernel error diffusion.
class _DiffusionPoint {
  final int dx; // offset horizontal (baris sama = 0)
  final int dy; // offset baris berikutnya
  final int weight;

  const _DiffusionPoint(this.dx, this.dy, this.weight);
}

/// Kernel error diffusion generik (data, bukan kode) — satu implementasi
/// loop untuk semua algoritma; bobot & pembagi menentukan perilaku.
class _DiffusionKernel {
  final int divisor;
  final List<_DiffusionPoint> points;

  const _DiffusionKernel(this.divisor, this.points);

  static const floydSteinberg = _DiffusionKernel(16, [
    _DiffusionPoint(1, 0, 7),
    _DiffusionPoint(-1, 1, 3),
    _DiffusionPoint(0, 1, 5),
    _DiffusionPoint(1, 1, 1),
  ]);

  static const atkinson = _DiffusionKernel(8, [
    _DiffusionPoint(1, 0, 1),
    _DiffusionPoint(2, 0, 1),
    _DiffusionPoint(-1, 1, 1),
    _DiffusionPoint(0, 1, 1),
    _DiffusionPoint(1, 1, 1),
    _DiffusionPoint(0, 2, 1),
  ]);

  static const burkes = _DiffusionKernel(32, [
    _DiffusionPoint(1, 0, 8),
    _DiffusionPoint(2, 0, 4),
    _DiffusionPoint(-2, 1, 2),
    _DiffusionPoint(-1, 1, 4),
    _DiffusionPoint(0, 1, 8),
    _DiffusionPoint(1, 1, 4),
    _DiffusionPoint(2, 1, 2),
  ]);

  static const sierra = _DiffusionKernel(32, [
    _DiffusionPoint(1, 0, 5),
    _DiffusionPoint(2, 0, 3),
    _DiffusionPoint(-2, 1, 2),
    _DiffusionPoint(-1, 1, 4),
    _DiffusionPoint(0, 1, 5),
    _DiffusionPoint(1, 1, 4),
    _DiffusionPoint(2, 1, 2),
    _DiffusionPoint(-1, 2, 2),
    _DiffusionPoint(0, 2, 3),
    _DiffusionPoint(1, 2, 2),
  ]);

  static const jarvisJudiceNinke = _DiffusionKernel(48, [
    _DiffusionPoint(1, 0, 7),
    _DiffusionPoint(2, 0, 5),
    _DiffusionPoint(-2, 1, 3),
    _DiffusionPoint(-1, 1, 5),
    _DiffusionPoint(0, 1, 7),
    _DiffusionPoint(1, 1, 5),
    _DiffusionPoint(2, 1, 3),
    _DiffusionPoint(-2, 2, 1),
    _DiffusionPoint(-1, 2, 3),
    _DiffusionPoint(0, 2, 5),
    _DiffusionPoint(1, 2, 3),
    _DiffusionPoint(2, 2, 1),
  ]);

  static const stucki = _DiffusionKernel(42, [
    _DiffusionPoint(1, 0, 8),
    _DiffusionPoint(2, 0, 4),
    _DiffusionPoint(-2, 1, 2),
    _DiffusionPoint(-1, 1, 4),
    _DiffusionPoint(0, 1, 8),
    _DiffusionPoint(1, 1, 4),
    _DiffusionPoint(2, 1, 2),
    _DiffusionPoint(-2, 2, 1),
    _DiffusionPoint(-1, 2, 2),
    _DiffusionPoint(0, 2, 4),
    _DiffusionPoint(1, 2, 2),
    _DiffusionPoint(2, 2, 1),
  ]);
}

/// Utilitas pemrosesan gambar sebelum dikirim ke thermal printer.
///
/// Pipeline:
/// 1. Resize ke lebar cetak (divisible by 8)
/// 2. Grayscale
/// 3. Contrast enhancement (tergantung algoritma)
/// 4. Sharpen (foto/sketch saja)
/// 5. Dithering (sesuai pilihan algoritma)
class ImageProcessor {
  static const int _photoContrast = 38; // ~+15% perceptual
  static const int _logoContrast = 60; // ~+30% perceptual
  static const int _sketchContrast = 45; // ~+18% perceptual

  // ── Public API ──────────────────────────────────────────────────────────────

  /// Proses gambar untuk preview (kembalikan PNG bytes, jalan di background isolate).
  static Future<Uint8List> generatePreview({
    required img.Image source,
    required int printWidthPx,
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    final out = await _processInIsolate(source, printWidthPx, algorithm);
    return out.pngBytes!;
  }

  /// Proses gambar untuk dicetak (kembalikan img.Image B&W, jalan di background isolate).
  static Future<img.Image> processForPrint({
    required img.Image source,
    required int printWidthPx,
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    final out = await _processInIsolate(source, printWidthPx, algorithm);
    return img.Image.fromBytes(
      width: out.width,
      height: out.height,
      bytes: out.gray!.buffer,
      numChannels: 1,
    );
  }

  // ── Isolate Bridge ───────────────────────────────────────────────────────────

  static Future<_ProcessOutput> _processInIsolate(
    img.Image source,
    int printWidthPx,
    DitheringAlgorithm algorithm,
  ) {
    // Kirim raw RGBA ke worker via TransferableTypedData — menghindari
    // encode/decode PNG bolak-balik DAN salinan besar saat message passing.
    final rgba = source.getBytes(order: img.ChannelOrder.rgba);
    final transferable = TransferableTypedData.fromList([rgba]);

    return compute(
      _worker,
      [
        transferable,
        source.width,
        source.height,
        printWidthPx,
        algorithm.index,
      ],
    ).then((dynamic out) {
      // Wire: [outW:u32][outH:u32][pngLen:u32][gray:u8*w*h][png…]
      final data = (out as TransferableTypedData).materialize().asUint8List();
      final bd = ByteData.sublistView(data);
      final w = bd.getUint32(0);
      final h = bd.getUint32(4);
      final pngLen = bd.getUint32(8);
      final gray = Uint8List.sublistView(data, 12, 12 + w * h);
      final png = Uint8List.sublistView(data, 12 + w * h, 12 + w * h + pngLen);
      return _ProcessOutput(
        width: w,
        height: h,
        gray: Uint8List.fromList(gray),
        pngBytes: Uint8List.fromList(png),
      );
    });
  }

  /// Worker isolate: input RGBA mentah → proses → output grayscale + PNG.
  ///
  /// Format wire (big-endian):
  ///   IN : [TransferableTypedData(rgba), srcW, srcH, printWidthPx, algoIdx]
  ///   OUT: TransferableTypedData([outW:u32][outH:u32][pngLen:u32][gray][png…])
  static TransferableTypedData _worker(List<dynamic> args) {
    final rgba = (args[0] as TransferableTypedData).materialize().asUint8List();
    final srcW = args[1] as int;
    final srcH = args[2] as int;
    final printWidthPx = args[3] as int;
    final algorithm = DitheringAlgorithm.values[args[4] as int];

    final source = img.Image.fromBytes(
      width: srcW,
      height: srcH,
      bytes: rgba.buffer,
      order: img.ChannelOrder.rgba,
    );

    final result = _processSync(source, printWidthPx, algorithm);

    final outW = result.width;
    final outH = result.height;

    // Konversi eksplisit ke 1 channel agar byte layout pasti grayscale.
    final gray = result.convert(numChannels: 1).getBytes();
    if (gray.length != outW * outH) {
      throw StateError('Unexpected grayscale size: ${gray.length}');
    }

    final png = img.encodePng(result);

    final header = ByteData(12)
      ..setUint32(0, outW)
      ..setUint32(4, outH)
      ..setUint32(8, png.length);

    return TransferableTypedData.fromList([
      header.buffer.asUint8List(),
      gray,
      Uint8List.fromList(png),
    ]);
  }

  // ── Core Pipeline ─────────────────────────────────────────────────────────

  static img.Image _processSync(
      img.Image source, int printWidthPx, DitheringAlgorithm algorithm) {
    img.Image current = source;

    // 1. Auto-crop whitespace (hapus bagian kosong di tepi)
    current = autoCropWhitespace(current);

    // 2. Resize ke lebar printer (divisible by 8 — wajib untuk esc_pos_utils_plus)
    final targetWidth = (printWidthPx ~/ 8) * 8;
    if (current.width != targetWidth) {
      current = img.copyResize(
        current,
        width: targetWidth,
        interpolation: img.Interpolation.cubic,
      );
    }

    // 3. Grayscale
    current = img.grayscale(current);

    // 4. Contrast enhancement & preprocess (tergantung algoritma)
    switch (algorithm) {
      case DitheringAlgorithm.floydSteinberg:
        current = _adjustContrast(current, _photoContrast);
        current = _sharpen(current);
        break;
      case DitheringAlgorithm.atkinson:
        current = _adjustContrast(current, _logoContrast);
        break;
      case DitheringAlgorithm.sketch:
        current = _adjustContrast(current, _sketchContrast);
        current = _sharpen(current);
        break;
      case DitheringAlgorithm.bayerMatrix:
      case DitheringAlgorithm.blackAndWhite:
      case DitheringAlgorithm.burkes:
      case DitheringAlgorithm.sierra:
        current = _adjustContrast(current, _photoContrast);
        break;
      case DitheringAlgorithm.jarvisJudiceNinke:
      case DitheringAlgorithm.stucki:
        current = _adjustContrast(current, _logoContrast);
        current = _sharpen(current);
        break;
    }

    // 5. Dithering sesuai algoritma yang dipilih
    switch (algorithm) {
      case DitheringAlgorithm.floydSteinberg:
        current = _errorDiffuse(current, _DiffusionKernel.floydSteinberg);
      case DitheringAlgorithm.atkinson:
        current = _errorDiffuse(current, _DiffusionKernel.atkinson);
      case DitheringAlgorithm.blackAndWhite:
        current = _blackAndWhite(current);
      case DitheringAlgorithm.bayerMatrix:
        current = _bayerMatrixDither(current);
      case DitheringAlgorithm.sketch:
        current = _sketchDither(current);
      case DitheringAlgorithm.burkes:
        current = _errorDiffuse(current, _DiffusionKernel.burkes);
      case DitheringAlgorithm.sierra:
        current = _errorDiffuse(current, _DiffusionKernel.sierra);
      case DitheringAlgorithm.jarvisJudiceNinke:
        current = _errorDiffuse(current, _DiffusionKernel.jarvisJudiceNinke);
      case DitheringAlgorithm.stucki:
        current = _errorDiffuse(current, _DiffusionKernel.stucki);
    }

    return current;
  }

  // ── Adjustments ───────────────────────────────────────────────────────────

  /// Kontras menggunakan formula perceptual: factor = 259(C+255) / 255(259-C)
  static img.Image _adjustContrast(img.Image image, int amount) {
    final factor = (259.0 * (amount + 255)) / (255.0 * (259 - amount));
    final out = img.Image(width: image.width, height: image.height);
    for (int y = 0; y < image.height; y++) {
      for (int x = 0; x < image.width; x++) {
        final p = image.getPixel(x, y);
        final v = (factor * (p.r - 128) + 128).round().clamp(0, 255);
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    return out;
  }

  /// Sharpen menggunakan Laplacian kernel [0,-1,0;-1,5,-1;0,-1,0]
  static img.Image _sharpen(img.Image image) {
    final w = image.width;
    final h = image.height;
    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (x == 0 || x == w - 1 || y == 0 || y == h - 1) {
          final v = image.getPixel(x, y).r.toInt().clamp(0, 255);
          out.setPixelRgba(x, y, v, v, v, 255);
          continue;
        }
        final c = image.getPixel(x, y).r;
        final n = image.getPixel(x, y - 1).r;
        final s = image.getPixel(x, y + 1).r;
        final e = image.getPixel(x + 1, y).r;
        final ww = image.getPixel(x - 1, y).r;
        final v = (5 * c - n - s - e - ww).toInt().clamp(0, 255);
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    return out;
  }

  // ── Dithering Algorithms ──────────────────────────────────────────────────
  /// Error diffusion generik — dipakai semua algoritma berbasis kernel.
  ///
  /// Perilaku identik dengan implementasi per-algoritma lama: bobot &
  /// pembagi dari [_DiffusionKernel] menentukan distribusi error.
  static img.Image _errorDiffuse(img.Image gray, _DiffusionKernel kernel) {
    final w = gray.width;
    final h = gray.height;

    // Buffer float untuk akumulasi error (efisien & presisi).
    final buf = Float64List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        buf[y * w + x] = gray.getPixel(x, y).r.toDouble();
      }
    }

    final out = img.Image(width: w, height: h);
    final pts = kernel.points;
    final div = kernel.divisor;

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final old = buf[y * w + x].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        final error = old - newVal;
        final v = newVal.toInt();
        out.setPixelRgba(x, y, v, v, v, 255);

        for (final pt in pts) {
          final nx = x + pt.dx;
          final ny = y + pt.dy;
          if (nx >= 0 && nx < w && ny < h) {
            buf[ny * w + nx] += error * pt.weight / div;
          }
        }
      }
    }
    return out;
  }

  // ── Additional Dithering Algorithms ────────────────────────────────────────

  /// Simple Black & White threshold - tanpa dithering
  static img.Image _blackAndWhite(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final out = img.Image(width: w, height: h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final v = gray.getPixel(x, y).r < 128 ? 0 : 255;
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    return out;
  }

  /// Bayer Matrix (4x4) ordered dithering
  static final List<List<int>> _bayer4x4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
  ];

  static img.Image _bayerMatrixDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final out = img.Image(width: w, height: h);
    const threshold = 128;
    const scale = 16;

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pixel = gray.getPixel(x, y).r.toInt();
        final bayerValue = _bayer4x4[y % 4][x % 4] * (255 ~/ scale);
        final adjusted = pixel + bayerValue - 128;
        final v = adjusted < threshold ? 0 : 255;
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    return out;
  }

  /// Sketch effect - Edge detection dengan Sobel + threshold
  static img.Image _sketchDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final out = img.Image(width: w, height: h);

    // Sobel kernels
    const sobelX = [
      [-1, 0, 1],
      [-2, 0, 2],
      [-1, 0, 1],
    ];
    const sobelY = [
      [-1, -2, -1],
      [0, 0, 0],
      [1, 2, 1],
    ];

    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        double gx = 0;
        double gy = 0;

        for (int ky = -1; ky <= 1; ky++) {
          for (int kx = -1; kx <= 1; kx++) {
            final pixel = gray.getPixel(x + kx, y + ky).r.toDouble();
            gx += pixel * sobelX[ky + 1][kx + 1];
            gy += pixel * sobelY[ky + 1][kx + 1];
          }
        }

        final magnitude = math.sqrt(gx * gx + gy * gy).clamp(0, 255);
        // Invert untuk efek sketch (tepi putih, background hitam)
        final v = magnitude > AppConstants.sketchThreshold ? 0 : 255;
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }

    // Border pixels
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (x == 0 || x == w - 1 || y == 0 || y == h - 1) {
          out.setPixelRgba(x, y, 255, 255, 255, 255);
        }
      }
    }
    return out;
  }

  // ── New Algorithms: Jarvis-Judice-Ninke & Stucki ─────────────────────────────

  // ─── Auto Crop & Resize Utilities ───────────────────────────────────────────

  /// Auto-crop whitespace (bagian putih) dari gambar
  /// Mengembalikan gambar yang sudah di-crop ke area konten
  static img.Image autoCropWhitespace(img.Image image) {
    final w = image.width;
    final h = image.height;

    // Find top boundary
    int top = 0;
    for (int y = 0; y < h; y++) {
      bool hasContent = false;
      for (int x = 0; x < w; x++) {
        if (!_isPixelWhite(image.getPixel(x, y))) {
          hasContent = true;
          break;
        }
      }
      if (hasContent) {
        top = y;
        break;
      }
    }

    // Find bottom boundary
    int bottom = h - 1;
    for (int y = h - 1; y >= 0; y--) {
      bool hasContent = false;
      for (int x = 0; x < w; x++) {
        if (!_isPixelWhite(image.getPixel(x, y))) {
          hasContent = true;
          break;
        }
      }
      if (hasContent) {
        bottom = y;
        break;
      }
    }

    // Add small padding
    const padding = 10;
    top = (top - padding).clamp(0, h - 1);
    bottom = (bottom + padding).clamp(0, h - 1);

    final newHeight = bottom - top + 1;
    if (newHeight <= 0 || newHeight >= h) return image;

    return img.copyCrop(image, x: 0, y: top, width: w, height: newHeight);
  }

  /// Cek apakah pixel dianggap putih (background)
  static bool _isPixelWhite(img.Pixel pixel) {
    // Consider pixel as white if luminance > 240
    final luminance = img.getLuminance(pixel);
    return luminance > AppConstants.whiteLuminanceThreshold;
  }

  /// Resize gambar ke lebar tertentu, height menyesuaikan
  static img.Image resizeToWidth(img.Image image, int targetWidth) {
    if (image.width == targetWidth) return image;

    final scale = targetWidth / image.width;
    final targetHeight = (image.height * scale).toInt();

    return img.copyResize(
      image,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.cubic,
    );
  }
}

/// Hasil proses worker isolate: dimensi + grayscale mentah + PNG preview.
class _ProcessOutput {
  final int width;
  final int height;
  final Uint8List? gray; // 1 byte/piksel
  final Uint8List? pngBytes;

  const _ProcessOutput({
    required this.width,
    required this.height,
    this.gray,
    this.pngBytes,
  });
}
