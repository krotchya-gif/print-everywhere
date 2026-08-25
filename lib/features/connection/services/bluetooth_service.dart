import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import '../models/printer_device.dart';
import 'printer_transport.dart';

class BluetoothPrinterService implements PrinterTransport {
  BluetoothConnection? _connection;
  PrinterDevice? _connectedDevice;

  @override
  bool get isConnected =>
      _connection != null && (_connection?.isConnected ?? false);

  @override
  PrinterDevice? get connectedDevice => _connectedDevice;

  /// Ambil daftar perangkat Bluetooth yang sudah di-pair
  Future<List<BluetoothDevice>> getPairedDevices() async {
    try {
      final devices = await FlutterBluetoothSerial.instance.getBondedDevices();
      return devices;
    } catch (e) {
      throw Exception('Gagal mendapatkan paired devices: $e');
    }
  }

  /// Cek apakah Bluetooth aktif
  Future<bool> isBluetoothEnabled() async {
    final state = await FlutterBluetoothSerial.instance.state;
    return state == BluetoothState.STATE_ON;
  }

  /// Minta user untuk mengaktifkan Bluetooth
  Future<bool?> requestEnableBluetooth() async {
    return await FlutterBluetoothSerial.instance.requestEnable();
  }

  /// Connect ke Bluetooth printer via MAC address
  Future<bool> connect(BluetoothDevice device) async {
    try {
      await disconnect();

      _connection = await BluetoothConnection.toAddress(device.address).timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw Exception(
          'Koneksi timeout (15 detik). Pastikan printer menyala dan dalam jangkauan.',
        ),
      );

      if (_connection?.isConnected ?? false) {
        _connectedDevice = PrinterDevice(
          id: device.address,
          name: device.name ?? 'Unknown',
          address: device.address,
          connectionType: ConnectionType.bluetooth,
        );
        return true;
      }
      return false;
    } on Exception {
      _connection = null;
      _connectedDevice = null;
      rethrow;
    } catch (e) {
      _connection = null;
      _connectedDevice = null;
      throw Exception('Gagal connect ke ${device.name ?? device.address}: $e');
    }
  }

  /// Connect menggunakan PrinterDevice
  Future<bool> connectDevice(PrinterDevice device) async {
    final btDevice =
        BluetoothDevice(address: device.address, name: device.name);
    final result = await connect(btDevice);
    if (result) {
      _connectedDevice = device.copyWith(isConnected: true);
    }
    return result;
  }

  /// Kirim data bytes ke printer
  @override
  Future<bool> sendData(Uint8List data) async {
    if (!isConnected || _connection == null) {
      throw Exception('Printer tidak terhubung');
    }

    try {
      _connection!.output.add(data);
      await _connection!.output.allSent;
      return true;
    } catch (e) {
      throw Exception('Gagal mengirim data: $e');
    }
  }

  /// Putuskan koneksi
  @override
  Future<void> disconnect() async {
    try {
      await _connection?.close();
    } catch (e) {
      debugPrint('[BluetoothService] Error during disconnect: $e');
    }
    _connection = null;
    _connectedDevice = null;
  }

  @override
  void dispose() {
    disconnect();
  }
}
