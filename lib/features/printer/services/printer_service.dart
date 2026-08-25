import 'package:flutter/foundation.dart';

import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/services/printer_transport.dart';
import '../../../core/constants/app_constants.dart';

/// Service tunggal untuk routing print ke koneksi yang sesuai.
///
/// Bergantung pada abstraksi [PrinterTransport] (bukan service konkret),
/// sehingga mudah di-mock saat testing.
///
/// Tanggung jawab pipeline pengiriman:
/// - Chunked send dengan callback progress (progress bar yang jujur)
/// - Retry otomatis [AppConstants.maxRetries]× + auto-reconnect
/// - Multi-copy (payload diulang, tiap salinan diakhiri cut dari builder)
/// - Injeksi perintah init/reset ESC/POS kustom per printer
class PrinterService {
  final ConnectionProvider _connectionProvider;

  PrinterService(this._connectionProvider);

  PrinterDevice? get activePrinter => _connectionProvider.activePrinter;
  bool get isConnected => _connectionProvider.isConnected;

  /// Kirim bytes ke printer aktif via transport yang sesuai.
  ///
  /// [copies] mengulang payload sebanyak N salinan.
  /// [onProgress] menerima (bytesTerkirim, bytesTotal) akumulatif.
  ///
  /// Return true bila berhasil; throw setelah semua percobaan gagal.
  Future<bool> print(
    List<int> bytes, {
    int copies = 1,
    void Function(int sent, int total)? onProgress,
  }) async {
    final printer = _connectionProvider.activePrinter;
    if (printer == null || !printer.isConnected) {
      throw Exception('Tidak ada printer yang terhubung');
    }

    final payload = buildPayload(bytes, printer, copies: copies);
    final data = Uint8List.fromList(payload);
    const chunkSize = AppConstants.printChunkBytes;

    Object? lastError;
    for (int attempt = 1; attempt <= AppConstants.maxRetries; attempt++) {
      try {
        final transport = await _ensureTransport();
        await _sendChunked(transport, data, chunkSize, onProgress);
        return true;
      } catch (e) {
        lastError = e;
        debugPrint(
          '[PrinterService] Attempt $attempt/${AppConstants.maxRetries} gagal: $e',
        );
        // Putuskan transport bermasalah agar percobaan berikutnya reconnect.
        await _safeDisconnect();
        if (attempt < AppConstants.maxRetries) {
          await Future.delayed(
            const Duration(milliseconds: AppConstants.printRetryDelayMs),
          );
        }
      }
    }
    throw Exception(
        'Gagal mengirim setelah ${AppConstants.maxRetries} percobaan: $lastError');
  }

  /// Susun payload final: init kustom + data×copies + reset kustom.
  @visibleForTesting
  static List<int> buildPayload(
    List<int> bytes,
    PrinterDevice printer, {
    int copies = 1,
  }) {
    final out = <int>[];
    out.addAll(parseHexCommands(printer.initCommandsHex));
    for (int i = 0; i < copies; i++) {
      out.addAll(bytes);
    }
    out.addAll(parseHexCommands(printer.resetCommandsHex));
    return out;
  }

  /// Parse string perintah hex ("1B 40" / "1B40") menjadi bytes.
  /// Pasangan hex tidak valid dilewati dengan warning — bukan crash.
  @visibleForTesting
  static List<int> parseHexCommands(String hex) {
    if (hex.trim().isEmpty) return const [];
    final cleaned = hex.replaceAll(RegExp(r'[\s:,;-]'), '');
    if (cleaned.isEmpty) return const [];
    if (cleaned.length.isOdd) {
      debugPrint('[PrinterService] Hex command ganjil, diabaikan: "$hex"');
      return const [];
    }
    final out = <int>[];
    for (int i = 0; i < cleaned.length; i += 2) {
      final v = int.tryParse(cleaned.substring(i, i + 2), radix: 16);
      if (v == null) {
        debugPrint(
            '[PrinterService] Hex tidak valid "$hex" — seluruh perintah diabaikan');
        return const [];
      }
      out.add(v);
    }
    return out;
  }

  /// Pastikan terhubung (auto-reconnect bila perlu) dan kembalikan transport.
  Future<PrinterTransport> _ensureTransport() async {
    var transport = _connectionProvider.activeTransport;
    if (_connectionProvider.isConnected &&
        transport != null &&
        transport.isConnected) {
      return transport;
    }

    debugPrint('[PrinterService] Tidak terhubung — mencoba auto-reconnect...');
    await _connectionProvider.tryAutoReconnect();

    transport = _connectionProvider.activeTransport;
    if (!_connectionProvider.isConnected ||
        transport == null ||
        !transport.isConnected) {
      throw Exception('Printer tidak dapat dihubungkan (auto-reconnect gagal)');
    }
    return transport;
  }

  /// Kirim per-chunk + laporkan progress akumulatif.
  Future<void> _sendChunked(
    PrinterTransport transport,
    Uint8List data,
    int chunkSize,
    void Function(int sent, int total)? onProgress,
  ) async {
    var sent = 0;
    for (int offset = 0; offset < data.length; offset += chunkSize) {
      final end = (offset + chunkSize) > data.length
          ? data.length
          : (offset + chunkSize);
      final chunk = Uint8List.sublistView(data, offset, end);
      final ok = await transport.sendData(chunk);
      if (!ok) {
        throw Exception('Transport menolak data (offset $offset)');
      }
      sent = end;
      onProgress?.call(sent, data.length);
    }
    if (sent < data.length && data.isNotEmpty) {
      throw StateError('Pengiriman belum lengkap ($sent/${data.length})');
    }
  }

  Future<void> _safeDisconnect() async {
    try {
      await _connectionProvider.activeTransport?.disconnect();
    } catch (e) {
      debugPrint('[PrinterService] Disconnect saat cleanup gagal: $e');
    }
  }
}
