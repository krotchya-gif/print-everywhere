import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usb_serial/usb_serial.dart';
import '../models/printer_device.dart';
import '../services/bluetooth_service.dart';
import '../services/wifi_service.dart';
import '../services/usb_service.dart';
import '../services/printer_transport.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/permission_helper.dart';

enum ConnectionState {
  idle,
  scanning,
  connecting,
  connected,
  reconnecting,
  error
}

class ConnectionProvider extends ChangeNotifier {
  final BluetoothPrinterService _btService = BluetoothPrinterService();
  final WifiPrinterService _wifiService = WifiPrinterService();
  final UsbPrinterService _usbService = UsbPrinterService();

  ConnectionState _state = ConnectionState.idle;
  PrinterDevice? _activePrinter;
  String _errorMessage = '';
  String _reconnectingName = '';

  List<BluetoothDevice> _btDevices = [];
  List<UsbDevice> _usbDevices = [];
  List<PrinterDevice> _savedPrinters = [];

  static const _kLastPrinterKey = 'last_printer';
  static const _kSavedPrintersKey = 'saved_printers';

  ConnectionState get state => _state;
  PrinterDevice? get activePrinter => _activePrinter;
  String get errorMessage => _errorMessage;
  bool get isConnected => _activePrinter?.isConnected ?? false;
  bool get isReconnecting => _state == ConnectionState.reconnecting;
  String get reconnectingName => _reconnectingName;
  List<BluetoothDevice> get btDevices => _btDevices;
  List<UsbDevice> get usbDevices => _usbDevices;
  List<PrinterDevice> get savedPrinters => _savedPrinters;

  BluetoothPrinterService get bluetoothService => _btService;
  WifiPrinterService get wifiService => _wifiService;
  UsbPrinterService get usbService => _usbService;

  /// Transport aktif sesuai tipe koneksi printer saat ini.
  /// Null bila belum ada printer aktif / tipe tidak dikenal.
  /// Konsumen (mis. PrinterService) cukup bergantung pada abstraksi
  /// [PrinterTransport], bukan pada service konkret.
  PrinterTransport? get activeTransport {
    switch (_activePrinter?.connectionType) {
      case ConnectionType.bluetooth:
        return _btService;
      case ConnectionType.wifi:
        return _wifiService;
      case ConnectionType.usb:
        return _usbService;
      case null:
        return null;
    }
  }

  // ─── Auto-reconnect ────────────────────────────────────────────────────────

  /// Coba hubungkan ulang ke printer terakhir yang digunakan.
  /// Dipanggil saat aplikasi dibuka. Tidak memblokir UI.
  Future<void> tryAutoReconnect() async {
    if (isConnected) return;

    final saved = await _loadSavedPrinter();
    if (saved == null) return;

    _reconnectingName = saved.name;
    _setState(ConnectionState.reconnecting);

    try {
      bool success = false;

      switch (saved.connectionType) {
        case ConnectionType.bluetooth:
          final hasPermission =
              await PermissionHelper.requestBluetoothPermissions();
          if (!hasPermission) break;
          success = await _btService.connectDevice(saved).timeout(
                const Duration(
                    seconds: AppConstants.bluetoothConnectTimeoutSec),
                onTimeout: () => false,
              );
          if (success) _activePrinter = saved.copyWith(isConnected: true);

        case ConnectionType.wifi:
          success = await _wifiService.connectDevice(saved).timeout(
                const Duration(seconds: AppConstants.wifiConnectTimeoutSec),
                onTimeout: () => false,
              );
          if (success) _activePrinter = saved.copyWith(isConnected: true);

        case ConnectionType.usb:
          // USB tidak bisa auto-reconnect tanpa interaksi fisik user
          break;
      }

      if (success) {
        _setState(ConnectionState.connected);
      } else {
        _reconnectingName = '';
        _setState(ConnectionState.idle);
      }
    } catch (_) {
      _reconnectingName = '';
      _setState(ConnectionState.idle);
    }
  }

  // ─── Bluetooth ─────────────────────────────────────────────────────────────

  Future<bool> checkBluetoothEnabled() async {
    return await _btService.isBluetoothEnabled();
  }

  Future<void> enableBluetooth() async {
    await _btService.requestEnableBluetooth();
  }

  Future<void> scanBluetoothDevices() async {
    _setState(ConnectionState.scanning);
    _btDevices = [];
    notifyListeners();

    try {
      final hasPermission =
          await PermissionHelper.requestBluetoothPermissions();
      if (!hasPermission) {
        _setError('Permission Bluetooth ditolak');
        return;
      }
      _btDevices = await _btService.getPairedDevices();
      _setState(ConnectionState.idle);
    } catch (e) {
      _setError(e.toString());
    }
  }

  Future<bool> connectBluetooth(BluetoothDevice device,
      {PrinterWidth paperWidth = PrinterWidth.mm58}) async {
    _setState(ConnectionState.connecting);
    try {
      final result = await _btService.connect(device);
      if (result) {
        _activePrinter = PrinterDevice(
          id: device.address,
          name: device.name ?? 'BT Printer',
          address: device.address,
          connectionType: ConnectionType.bluetooth,
          paperWidth: paperWidth,
          isConnected: true,
        );
        await _savePrinter(_activePrinter!);
        await _addToSavedPrinters(_activePrinter!);
        _setState(ConnectionState.connected);
        return true;
      }
      _setError('Koneksi gagal');
      return false;
    } catch (e) {
      _setError(e.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  // ─── WiFi ───────────────────────────────────────────────────────────────────

  Future<bool> connectWifi(
    String host,
    int port, {
    PrinterWidth paperWidth = PrinterWidth.mm58,
  }) async {
    _setState(ConnectionState.connecting);
    try {
      final result =
          await _wifiService.connect(host, port: port, paperWidth: paperWidth);
      if (result) {
        _activePrinter = _wifiService.connectedDevice;
        if (_activePrinter != null) {
          await _savePrinter(_activePrinter!);
          await _addToSavedPrinters(_activePrinter!);
        }
        _setState(ConnectionState.connected);
        return true;
      }
      _setError('Koneksi gagal');
      return false;
    } catch (e) {
      _setError(e.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  // ─── USB ────────────────────────────────────────────────────────────────────

  Future<void> scanUsbDevices() async {
    _setState(ConnectionState.scanning);
    _usbDevices = [];
    notifyListeners();

    try {
      _usbDevices = await _usbService.getDevices();
      _setState(ConnectionState.idle);
    } catch (e) {
      _setError(e.toString());
    }
  }

  Future<bool> connectUsb(UsbDevice device,
      {PrinterWidth paperWidth = PrinterWidth.mm58}) async {
    _setState(ConnectionState.connecting);
    try {
      final result = await _usbService.connect(device, paperWidth: paperWidth);
      if (result) {
        _activePrinter = _usbService.connectedDevice;
        if (_activePrinter != null) {
          await _savePrinter(_activePrinter!);
          await _addToSavedPrinters(_activePrinter!);
        }
        _setState(ConnectionState.connected);
        return true;
      }
      _setError('Koneksi USB gagal');
      return false;
    } catch (e) {
      _setError(e.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  // ─── Disconnect ─────────────────────────────────────────────────────────────

  Future<void> disconnect() async {
    if (_activePrinter == null) return;

    switch (_activePrinter!.connectionType) {
      case ConnectionType.bluetooth:
        await _btService.disconnect();
      case ConnectionType.wifi:
        await _wifiService.disconnect();
      case ConnectionType.usb:
        await _usbService.disconnect();
    }

    await _clearSavedPrinter();
    _activePrinter = null;
    _setState(ConnectionState.idle);
  }

  // ─── Paper Width ────────────────────────────────────────────────────────────

  void setPaperWidth(PrinterWidth width) {
    if (_activePrinter != null) {
      _activePrinter = _activePrinter!.copyWith(paperWidth: width);
      _savePrinter(_activePrinter!);
      notifyListeners();
    }
  }

  // ─── Persistence ────────────────────────────────────────────────────────────

  Future<void> _savePrinter(PrinterDevice device) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLastPrinterKey, jsonEncode(device.toMap()));
    } on FormatException catch (e) {
      debugPrint('[ConnectionProvider] Failed to serialize printer: $e');
    } catch (e) {
      debugPrint('[ConnectionProvider] Failed to persist last printer: $e');
    }
  }

  Future<PrinterDevice?> _loadSavedPrinter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString(_kLastPrinterKey);
      if (json == null) return null;
      return PrinterDevice.fromMap(jsonDecode(json) as Map<String, dynamic>);
    } on FormatException catch (e) {
      // Data tersimpan korup → reset agar tidak gagal berulang.
      debugPrint('[ConnectionProvider] Corrupt saved printer, resetting: $e');
      await _clearSavedPrinter();
      return null;
    } catch (e) {
      debugPrint('[ConnectionProvider] Failed to load saved printer: $e');
      return null;
    }
  }

  Future<void> _clearSavedPrinter() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLastPrinterKey);
    } catch (e) {
      debugPrint('[ConnectionProvider] Failed to clear saved printer: $e');
    }
  }

  // ─── Saved Printers List ───────────────────────────────────────────────────

  /// Load daftar printer yang pernah tersimpan
  Future<void> loadSavedPrinters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = prefs.getStringList(_kSavedPrintersKey);
      if (jsonList != null) {
        _savedPrinters = jsonList
            .map((json) =>
                PrinterDevice.fromMap(jsonDecode(json) as Map<String, dynamic>))
            .toList();
        notifyListeners();
      }
    } on FormatException catch (e) {
      // Ada entri korup → buang semuanya & reset (data tidak valid).
      debugPrint(
          '[ConnectionProvider] Corrupt saved printers list, resetting: $e');
      _savedPrinters = [];
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kSavedPrintersKey);
      notifyListeners();
    } catch (e) {
      debugPrint('[ConnectionProvider] Failed to load saved printers: $e');
    }
  }

  /// Update data printer tersimpan (mis. custom init/reset command),
  /// termasuk last-printer bila yang diedit sedang aktif.
  Future<void> updateSavedPrinter(PrinterDevice device) async {
    final index = _savedPrinters.indexWhere((p) => p.address == device.address);
    if (index >= 0) {
      _savedPrinters[index] = device;
    } else {
      _savedPrinters.add(device);
    }
    final isActive = _activePrinter?.address == device.address;
    if (isActive) {
      _activePrinter = device.copyWith(isConnected: true);
    }
    notifyListeners();

    await _addToSavedPrinters(device);
    if (isActive && _activePrinter != null) {
      await _savePrinter(_activePrinter!);
    }
  }

  /// Tambah printer ke daftar tersimpan (jika belum ada)
  Future<void> _addToSavedPrinters(PrinterDevice device) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Cek apakah printer sudah ada (berdasarkan address)
      final existingIndex =
          _savedPrinters.indexWhere((p) => p.address == device.address);
      if (existingIndex >= 0) {
        // Update printer yang sudah ada
        _savedPrinters[existingIndex] = device;
      } else {
        // Tambah printer baru
        _savedPrinters.add(device);
      }

      // Simpan ke SharedPreferences
      final jsonList =
          _savedPrinters.map((p) => jsonEncode(p.toMap())).toList();
      await prefs.setStringList(_kSavedPrintersKey, jsonList);
      notifyListeners();
    } on FormatException catch (e) {
      debugPrint('[ConnectionProvider] Failed to serialize printer list: $e');
    } catch (e) {
      debugPrint('[ConnectionProvider] Failed to save printer list: $e');
    }
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  void _setState(ConnectionState newState) {
    _state = newState;
    if (newState != ConnectionState.error) _errorMessage = '';
    notifyListeners();
  }

  void _setError(String message) {
    _state = ConnectionState.error;
    _errorMessage = message;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = '';
    _state = ConnectionState.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _btService.dispose();
    _wifiService.dispose();
    _usbService.dispose();
    super.dispose();
  }
}
