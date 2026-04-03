import 'dart:typed_data';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';

/// Service tunggal untuk routing print ke koneksi yang sesuai
class PrinterService {
  final ConnectionProvider _connectionProvider;

  PrinterService(this._connectionProvider);

  PrinterDevice? get activePrinter => _connectionProvider.activePrinter;
  bool get isConnected => _connectionProvider.isConnected;

  /// Kirim bytes ke printer aktif sesuai ConnectionType
  Future<bool> print(List<int> bytes) async {
    final printer = _connectionProvider.activePrinter;

    if (printer == null || !printer.isConnected) {
      throw Exception('Tidak ada printer yang terhubung');
    }

    final data = Uint8List.fromList(bytes);

    switch (printer.connectionType) {
      case ConnectionType.bluetooth:
        return await _connectionProvider.bluetoothService.sendData(data);
      case ConnectionType.wifi:
        return await _connectionProvider.wifiService.sendData(data);
      case ConnectionType.usb:
        return await _connectionProvider.usbService.sendData(data);
    }
  }
}
