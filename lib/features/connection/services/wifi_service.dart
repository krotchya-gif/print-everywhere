import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../../core/constants/app_constants.dart';
import '../models/printer_device.dart';
import 'printer_transport.dart';

class WifiPrinterService implements PrinterTransport {
  Socket? _socket;
  PrinterDevice? _connectedDevice;

  /// Callback saat koneksi WiFi terputus tanpa perintah user
  /// (kabel/router cabut, printer mati, dll).
  void Function(PrinterDevice? device)? onConnectionLost;

  @override
  bool get isConnected => _socket != null;

  @override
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

      _watchSocketDone(_socket!);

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

  /// Deteksi koneksi mati sungguhan lewat [Socket.done].
  /// Guard identitas mencegah false-positive saat disconnect manual.
  void _watchSocketDone(Socket socket) {
    socket.done.then((_) {
      _handleUnexpectedClose(socket);
    }).catchError((Object e) {
      debugPrint('[WifiService] Socket error: $e');
      _handleUnexpectedClose(socket);
    });
  }

  void _handleUnexpectedClose(Socket socket) {
    if (!identical(_socket, socket)) return; // sudah di-disconnect manual

    debugPrint('[WifiService] Connection lost: ${_connectedDevice?.name}');
    _socket = null;
    final device = _connectedDevice;
    _connectedDevice = null;
    onConnectionLost?.call(device);
  }

  /// Connect menggunakan PrinterDevice
  Future<bool> connectDevice(PrinterDevice device) async {
    final parts = device.address.split(':');
    final host = parts[0];
    final port = parts.length > 1
        ? int.tryParse(parts[1]) ?? AppConstants.defaultWifiPort
        : AppConstants.defaultWifiPort;

    final result =
        await connect(host, port: port, paperWidth: device.paperWidth);
    if (result) {
      _connectedDevice = device.copyWith(isConnected: true);
    }
    return result;
  }

  /// Kirim data bytes ke printer
  @override
  Future<bool> sendData(Uint8List data) async {
    if (_socket == null) {
      throw Exception('Printer tidak terhubung');
    }

    try {
      _socket!.add(data);
      await _socket!.flush();
      return true;
    } on SocketException catch (e) {
      // Koneksi mati saat kirim — bersihkan state & laporkan.
      _handleUnexpectedClose(_socket!);
      throw Exception('Koneksi printer terputus: ${e.message}');
    } catch (e) {
      throw Exception('Gagal mengirim data: $e');
    }
  }

  /// Putuskan koneksi
  @override
  Future<void> disconnect() async {
    final socket = _socket;
    // Kosongkan state DULU agar watcher done tidak menganggap putus tak disengaja.
    _socket = null;
    _connectedDevice = null;

    if (socket != null) {
      try {
        await socket.flush();
        await socket.close();
        await socket.done.timeout(
          const Duration(seconds: 2),
          onTimeout: () => debugPrint('[WifiService] Socket close timeout'),
        );
      } catch (e) {
        debugPrint('[WifiService] Error during disconnect: $e');
      }
    }
  }

  /// Ping test — cek apakah host:port bisa dijangkau
  static Future<bool> pingPrinter(String host,
      {int port = AppConstants.defaultWifiPort}) async {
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

  @override
  void dispose() {
    disconnect();
  }
}
