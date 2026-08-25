import 'dart:typed_data';

import '../models/printer_device.dart';

/// Abstraksi jalur komunikasi ke printer (Bluetooth / WiFi / USB).
///
/// Layer print (`PrinterService`) bergantung pada abstraksi ini,
/// bukan pada service konkret — memudahkan testing (mock transport)
/// dan penambahan tipe koneksi baru.
abstract class PrinterTransport {
  bool get isConnected;
  PrinterDevice? get connectedDevice;

  /// Kirim bytes mentah ke printer.
  /// Return true bila berhasil; throw bila koneksi bermasalah.
  Future<bool> sendData(Uint8List data);

  Future<void> disconnect();

  void dispose();
}
