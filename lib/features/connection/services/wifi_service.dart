import 'dart:io';
import 'dart:typed_data';
import '../../../core/constants/app_constants.dart';
import '../models/printer_device.dart';

class WifiPrinterService {
  Socket? _socket;
  PrinterDevice? _connectedDevice;

  bool get isConnected => _socket != null;

  PrinterDevice? get connectedDevice => _connectedDevice;

  /// Connect ke thermal printer via TCP/IP
  Future<bool> connect(
    String host, {
    int port = AppConstants.defaultWifiPort,
    PrinterWidth paperWidth = PrinterWidth.mm58,
  }) async {
    try {
      await disconnect();

      _socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: AppConstants.connectionTimeoutSec),
      );

      _connectedDevice = PrinterDevice(
        id: '$host:$port',
        name: 'WiFi Printer ($host)',
        address: '$host:$port',
        connectionType: ConnectionType.wifi,
        paperWidth: paperWidth,
        isConnected: true,
      );

      return true;
    } on SocketException catch (e) {
      _socket = null;
      _connectedDevice = null;
      throw Exception('Gagal connect ke $host:$port — ${e.message}');
    } catch (e) {
      _socket = null;
      _connectedDevice = null;
      throw Exception('Gagal connect: $e');
    }
  }

  /// Connect menggunakan PrinterDevice
  Future<bool> connectDevice(PrinterDevice device) async {
    final parts = device.address.split(':');
    final host = parts[0];
    final port =
        parts.length > 1 ? int.tryParse(parts[1]) ?? AppConstants.defaultWifiPort : AppConstants.defaultWifiPort;

    final result = await connect(host, port: port, paperWidth: device.paperWidth);
    if (result) {
      _connectedDevice = device.copyWith(isConnected: true);
    }
    return result;
  }

  /// Kirim data bytes ke printer
  Future<bool> sendData(Uint8List data) async {
    if (_socket == null) {
      throw Exception('Printer tidak terhubung');
    }

    try {
      _socket!.add(data);
      await _socket!.flush();
      return true;
    } catch (e) {
      throw Exception('Gagal mengirim data: $e');
    }
  }

  /// Putuskan koneksi
  Future<void> disconnect() async {
    try {
      await _socket?.flush();
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    _connectedDevice = null;
  }

  /// Ping test — cek apakah host:port bisa dijangkau
  static Future<bool> pingPrinter(String host, {int port = AppConstants.defaultWifiPort}) async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 3),
      );
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    disconnect();
  }
}
