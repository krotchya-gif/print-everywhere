import 'dart:typed_data';
import 'package:usb_serial/usb_serial.dart';
import '../models/printer_device.dart';

class UsbPrinterService {
  UsbPort? _port;
  PrinterDevice? _connectedDevice;

  bool get isConnected => _port != null;

  PrinterDevice? get connectedDevice => _connectedDevice;

  /// Ambil daftar USB devices yang terdeteksi
  Future<List<UsbDevice>> getDevices() async {
    try {
      final devices = await UsbSerial.listDevices();
      return devices;
    } catch (e) {
      throw Exception('Gagal mendeteksi USB device: $e');
    }
  }

  /// Connect ke USB printer
  Future<bool> connect(
    UsbDevice device, {
    PrinterWidth paperWidth = PrinterWidth.mm58,
  }) async {
    try {
      await disconnect();

      _port = await device.create();
      if (_port == null) {
        throw Exception('Gagal membuat koneksi USB');
      }

      final opened = await _port!.open();
      if (!opened) {
        throw Exception('Gagal membuka port USB');
      }

      await _port!.setDTR(true);
      await _port!.setRTS(true);
      _port!.setPortParameters(
        9600,
        UsbPort.DATABITS_8,
        UsbPort.STOPBITS_1,
        UsbPort.PARITY_NONE,
      );

      _connectedDevice = PrinterDevice(
        id: '${device.vid}:${device.pid}',
        name: device.productName ?? 'USB Printer',
        address: 'USB:${device.deviceId}',
        connectionType: ConnectionType.usb,
        paperWidth: paperWidth,
        isConnected: true,
      );

      return true;
    } catch (e) {
      _port = null;
      _connectedDevice = null;
      throw Exception('Gagal connect USB: $e');
    }
  }

  /// Connect menggunakan PrinterDevice (reconnect)
  Future<bool> connectDevice(PrinterDevice device) async {
    final devices = await getDevices();
    final addressParts = device.address.replaceFirst('USB:', '').split(':');
    final deviceId = addressParts.isNotEmpty ? int.tryParse(addressParts[0]) : null;

    UsbDevice? target;
    if (deviceId != null) {
      try {
        target = devices.firstWhere((d) => d.deviceId == deviceId);
      } catch (_) {}
    }
    target ??= devices.isNotEmpty ? devices.first : null;

    if (target == null) {
      throw Exception('USB printer tidak ditemukan');
    }

    return await connect(target, paperWidth: device.paperWidth);
  }

  /// Kirim data bytes ke printer
  Future<bool> sendData(Uint8List data) async {
    if (_port == null) {
      throw Exception('Printer tidak terhubung');
    }

    try {
      await _port!.write(data);
      return true;
    } catch (e) {
      throw Exception('Gagal mengirim data via USB: $e');
    }
  }

  /// Putuskan koneksi
  Future<void> disconnect() async {
    try {
      await _port?.close();
    } catch (_) {}
    _port = null;
    _connectedDevice = null;
  }

  void dispose() {
    disconnect();
  }
}
