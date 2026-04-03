import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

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
    final pngBytes = Uint8List.fromList(img.encodePng(source));
    return compute(
      _previewWorker,
      [pngBytes, printWidthPx, algorithm.index],
    );
  }

  /// Proses gambar untuk dicetak (kembalikan img.Image B&W, jalan di background isolate).
  static Future<img.Image> processForPrint({
    required img.Image source,
    required int printWidthPx,
    DitheringAlgorithm algorithm = DitheringAlgorithm.floydSteinberg,
  }) async {
    final pngBytes = Uint8List.fromList(img.encodePng(source));
    final resultBytes = await compute(
      _previewWorker,
      [pngBytes, printWidthPx, algorithm.index],
    );
    return img.decodePng(resultBytes)!;
  }

  // ── Isolate Worker ───────────────────────────────────────────────────────────

  static Uint8List _previewWorker(List<dynamic> args) {
    final pngBytes = args[0] as Uint8List;
    final printWidthPx = args[1] as int;
    final algorithm = DitheringAlgorithm.values[args[2] as int];

    final source = img.decodePng(pngBytes)!;
    final result = _processSync(source, printWidthPx, algorithm);
    return Uint8List.fromList(img.encodePng(result));
  }

  // ── Core Pipeline ─────────────────────────────────────────────────────────

  static img.Image _processSync(img.Image source, int printWidthPx, DitheringAlgorithm algorithm) {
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
        current = _floydSteinbergDither(current);
      case DitheringAlgorithm.atkinson:
        current = _atkinsonDither(current);
      case DitheringAlgorithm.blackAndWhite:
        current = _blackAndWhite(current);
      case DitheringAlgorithm.bayerMatrix:
        current = _bayerMatrixDither(current);
      case DitheringAlgorithm.sketch:
        current = _sketchDither(current);
      case DitheringAlgorithm.burkes:
        current = _burkesDither(current);
      case DitheringAlgorithm.sierra:
        current = _sierraDither(current);
      case DitheringAlgorithm.jarvisJudiceNinke:
        current = _jarvisJudiceNinkeDither(current);
      case DitheringAlgorithm.stucki:
        current = _stuckiDither(current);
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

  /// Floyd-Steinberg dithering — terbaik untuk foto & screenshot.
  /// Mendistribusikan error ke 4 tetangga: kanan(7/16), bawah-kiri(3/16),
  /// bawah(5/16), bawah-kanan(1/16).
  static img.Image _floydSteinbergDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;

    // Buffer float untuk akumulasi error (lebih efisien dari List<List<double>>)
    final buf = Float64List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        buf[y * w + x] = gray.getPixel(x, y).r.toDouble();
      }
    }

    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final old = buf[y * w + x].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        final error = old - newVal;
        final v = newVal.toInt();
        out.setPixelRgba(x, y, v, v, v, 255);

        if (x + 1 < w) buf[y * w + x + 1] += error * 7 / 16;
        if (y + 1 < h) {
          if (x - 1 >= 0) buf[(y + 1) * w + x - 1] += error * 3 / 16;
          buf[(y + 1) * w + x] += error * 5 / 16;
          if (x + 1 < w) buf[(y + 1) * w + x + 1] += error / 16;
        }
      }
    }
    return out;
  }

  /// Atkinson dithering — terbaik untuk logo & ikon.
  /// Mendistribusikan hanya 3/4 error ke 6 tetangga (1/8 tiap tetangga).
  /// Menghasilkan garis lebih tajam / bersih.
  static img.Image _atkinsonDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;

    final buf = Float64List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        buf[y * w + x] = gray.getPixel(x, y).r.toDouble();
      }
    }

    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final old = buf[y * w + x].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        final e = (old - newVal) / 8.0;
        final v = newVal.toInt();
        out.setPixelRgba(x, y, v, v, v, 255);

        if (x + 1 < w) buf[y * w + x + 1] += e;
        if (x + 2 < w) buf[y * w + x + 2] += e;
        if (y + 1 < h) {
          if (x - 1 >= 0) buf[(y + 1) * w + x - 1] += e;
          buf[(y + 1) * w + x] += e;
          if (x + 1 < w) buf[(y + 1) * w + x + 1] += e;
        }
        if (y + 2 < h) buf[(y + 2) * w + x] += e;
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
        final v = magnitude > 50 ? 0 : 255;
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

  /// Burkes dithering - Error diffusion dengan 8 neighbor
  /// Matrix: [0, 0, 0, 8/32, 4/32]
  ///         [2/32, 4/32, 8/32, 4/32, 2/32]
  static img.Image _burkesDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final buf = Float64List(w * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        buf[y * w + x] = gray.getPixel(x, y).r.toDouble();
      }
    }

    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final old = buf[y * w + x].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        final error = (old - newVal) / 32.0;
        final v = newVal.toInt();
        out.setPixelRgba(x, y, v, v, v, 255);

        // Distribute error
        if (x + 1 < w) buf[y * w + x + 1] += error * 8;
        if (x + 2 < w) buf[y * w + x + 2] += error * 4;
        if (y + 1 < h) {
          if (x - 2 >= 0) buf[(y + 1) * w + x - 2] += error * 2;
          if (x - 1 >= 0) buf[(y + 1) * w + x - 1] += error * 4;
          buf[(y + 1) * w + x] += error * 8;
          if (x + 1 < w) buf[(y + 1) * w + x + 1] += error * 4;
          if (x + 2 < w) buf[(y + 1) * w + x + 2] += error * 2;
        }
      }
    }
    return out;
  }

  /// Sierra dithering - Error diffusion dengan 10 neighbor
  /// Matrix: [0, 0, 0, 5/32, 3/32]
  ///         [2/32, 4/32, 5/32, 4/32, 2/32]
  ///         [0, 2/32, 3/32, 2/32, 0]
  static img.Image _sierraDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final buf = Float64List(w * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        buf[y * w + x] = gray.getPixel(x, y).r.toDouble();
      }
    }

    final out = img.Image(width: w, height: h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final old = buf[y * w + x].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        final error = (old - newVal) / 32.0;
        final v = newVal.toInt();
        out.setPixelRgba(x, y, v, v, v, 255);

        // Distribute error
        if (x + 1 < w) buf[y * w + x + 1] += error * 5;
        if (x + 2 < w) buf[y * w + x + 2] += error * 3;
        if (y + 1 < h) {
          if (x - 2 >= 0) buf[(y + 1) * w + x - 2] += error * 2;
          if (x - 1 >= 0) buf[(y + 1) * w + x - 1] += error * 4;
          buf[(y + 1) * w + x] += error * 5;
          if (x + 1 < w) buf[(y + 1) * w + x + 1] += error * 4;
          if (x + 2 < w) buf[(y + 1) * w + x + 2] += error * 2;
        }
        if (y + 2 < h) {
          if (x - 1 >= 0) buf[(y + 2) * w + x - 1] += error * 2;
          buf[(y + 2) * w + x] += error * 3;
          if (x + 1 < w) buf[(y + 2) * w + x + 1] += error * 2;
        }
      }
    }
    return out;
  }

  // ── New Algorithms: Jarvis-Judice-Ninke & Stucki ─────────────────────────────

  /// Jarvis-Judice-Ninke dithering - Terbaik untuk teks struk.
  /// Error diffusion matrix 3 baris, divisor 48.
  /// Lebih tajam dari Floyd-Steinberg untuk teks.
  static img.Image _jarvisJudiceNinkeDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    // Buffer dengan padding untuk error propagation
    final errors = List.generate(h + 2, (_) => List<double>.filled(w + 4, 0.0));
    final out = img.Image(width: w, height: h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pixel = gray.getPixel(x, y);
        final oldGray = img.getLuminance(pixel) + errors[y][x + 2];
        final newGray = oldGray < 128 ? 0.0 : 255.0;
        final error = oldGray - newGray;

        out.setPixelRgb(x, y, newGray.toInt(), newGray.toInt(), newGray.toInt());

        // Row 0 (same row) - kanan
        if (x + 1 < w) errors[y][x + 3] += error * 7 / 48;
        if (x + 2 < w) errors[y][x + 4] += error * 5 / 48;

        // Row +1
        if (y + 1 < h) {
          if (x - 2 >= 0) errors[y + 1][x + 0] += error * 3 / 48;
          if (x - 1 >= 0) errors[y + 1][x + 1] += error * 5 / 48;
          errors[y + 1][x + 2] += error * 7 / 48;
          if (x + 1 < w) errors[y + 1][x + 3] += error * 5 / 48;
          if (x + 2 < w) errors[y + 1][x + 4] += error * 3 / 48;
        }

        // Row +2
        if (y + 2 < h) {
          if (x - 2 >= 0) errors[y + 2][x + 0] += error * 1 / 48;
          if (x - 1 >= 0) errors[y + 2][x + 1] += error * 3 / 48;
          errors[y + 2][x + 2] += error * 5 / 48;
          if (x + 1 < w) errors[y + 2][x + 3] += error * 3 / 48;
          if (x + 2 < w) errors[y + 2][x + 4] += error * 1 / 48;
        }
      }
    }
    return out;
  }

  /// Stucki dithering - Alternatif JJN, grain lebih halus untuk logo.
  /// Error diffusion matrix 3 baris, divisor 42.
  static img.Image _stuckiDither(img.Image gray) {
    final w = gray.width;
    final h = gray.height;
    final errors = List.generate(h + 2, (_) => List<double>.filled(w + 4, 0.0));
    final out = img.Image(width: w, height: h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pixel = gray.getPixel(x, y);
        final oldGray = img.getLuminance(pixel) + errors[y][x + 2];
        final newGray = oldGray < 128 ? 0.0 : 255.0;
        final error = oldGray - newGray;

        out.setPixelRgb(x, y, newGray.toInt(), newGray.toInt(), newGray.toInt());

        // Row 0 (same row) - kanan
        if (x + 1 < w) errors[y][x + 3] += error * 8 / 42;
        if (x + 2 < w) errors[y][x + 4] += error * 4 / 42;

        // Row +1
        if (y + 1 < h) {
          if (x - 2 >= 0) errors[y + 1][x + 0] += error * 2 / 42;
          if (x - 1 >= 0) errors[y + 1][x + 1] += error * 4 / 42;
          errors[y + 1][x + 2] += error * 8 / 42;
          if (x + 1 < w) errors[y + 1][x + 3] += error * 4 / 42;
          if (x + 2 < w) errors[y + 1][x + 4] += error * 2 / 42;
        }

        // Row +2
        if (y + 2 < h) {
          if (x - 2 >= 0) errors[y + 2][x + 0] += error * 1 / 42;
          if (x - 1 >= 0) errors[y + 2][x + 1] += error * 2 / 42;
          errors[y + 2][x + 2] += error * 4 / 42;
          if (x + 1 < w) errors[y + 2][x + 3] += error * 2 / 42;
          if (x + 2 < w) errors[y + 2][x + 4] += error * 1 / 42;
        }
      }
    }
    return out;
  }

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
    final padding = 10;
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
    return luminance > 240;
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
