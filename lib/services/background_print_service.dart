import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../features/connection/models/printer_device.dart';

/// Service wrapper untuk mengontrol background print service.
/// Memungkinkan aplikasi menerima print request tanpa harus dibuka.
class BackgroundPrintService {
  static const _channel =
      MethodChannel('com.printeverywhere.app/print_service');
  static const _eventChannel =
      EventChannel('com.printeverywhere.app/print_events');

  static final BackgroundPrintService _instance =
      BackgroundPrintService._internal();
  factory BackgroundPrintService() => _instance;
  BackgroundPrintService._internal();

  StreamSubscription? _eventSubscription;

  /// Callback saat ada print command dari native System Alert Dialog
  Function(String address, String type, String data, String charset)?
      onPrintCommand;

  /// Inisialisasi background service (idempotent — aman dipanggil ulang)
  Future<void> init() async {
    await _eventSubscription?.cancel();

    // Listen untuk print events dari native
    _eventSubscription = _eventChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'] as String?;
        if (type == 'print_command') {
          final address = event['address'] as String? ?? '';
          final printerType = event['printerType'] as String? ?? '';
          final data = event['data'] as String? ?? '';
          final charset = event['charset'] as String? ?? 'utf-8';
          onPrintCommand?.call(address, printerType, data, charset);
        }
      }
    });
  }

  /// Cek apakah service sedang berjalan
  Future<bool> isRunning() async {
    try {
      return await _channel.invokeMethod('isServiceRunning') ?? false;
    } catch (e) {
      debugPrint('[BackgroundPrintService] Error checking service status: $e');
      return false;
    }
  }

  /// Start foreground service
  Future<bool> startService({
    required String printerName,
    required String printerAddress,
    required String printerType,
  }) async {
    try {
      await _channel.invokeMethod('startService', {
        'printerName': printerName,
        'printerAddress': printerAddress,
        'printerType': printerType,
      });
      return true;
    } catch (e) {
      debugPrint('[BackgroundPrintService] Error starting service: $e');
      return false;
    }
  }

  /// Stop foreground service
  Future<bool> stopService() async {
    try {
      await _channel.invokeMethod('stopService');
      return true;
    } catch (e) {
      debugPrint('[BackgroundPrintService] Error stopping service: $e');
      return false;
    }
  }

  /// Cek apakah aplikasi punya permission untuk draw over other apps
  Future<bool> canDrawOverlays() async {
    try {
      return await _channel.invokeMethod('canDrawOverlays') ?? false;
    } catch (e) {
      debugPrint(
          '[BackgroundPrintService] Error checking overlay permission: $e');
      return false;
    }
  }

  /// Request permission untuk draw over other apps
  Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (e) {
      debugPrint(
          '[BackgroundPrintService] Error requesting overlay permission: $e');
    }
  }

  /// Tampilkan system alert dialog untuk print
  Future<void> showPrintDialog({
    required String printerName,
    required String printerAddress,
    required String printerType,
    required String printData,
  }) async {
    try {
      await _channel.invokeMethod('showPrintDialog', {
        'printerName': printerName,
        'printerAddress': printerAddress,
        'printerType': printerType,
        'printData': printData,
      });
    } catch (e) {
      debugPrint('[BackgroundPrintService] Error showing print dialog: $e');
    }
  }

  /// Start service dengan printer yang tersimpan
  Future<bool> startWithSavedPrinter(PrinterDevice? printer) async {
    if (printer == null) return false;

    // Check overlay permission first
    if (!await canDrawOverlays()) {
      await requestOverlayPermission();
      return false;
    }

    return await startService(
      printerName: printer.name,
      printerAddress: printer.address,
      printerType: printer.connectionType.name,
    );
  }

  void dispose() {
    _eventSubscription?.cancel();
    _eventSubscription = null;
  }
}
