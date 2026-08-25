import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionHelper {
  static const _platform =
      MethodChannel('com.printeverywhere.app/print_service');

  /// Ambil Android API level dari native (akurat; Platform.operatingSystemVersion
  /// hanya memberi versi kernel). Return null bila bukan Android / channel gagal.
  static Future<int?> androidSdkInt() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _platform.invokeMethod<int>('getAndroidSdkInt');
    } on PlatformException catch (e) {
      debugPrint('[PermissionHelper] getAndroidSdkInt failed: ${e.code}');
      return null;
    }
  }

  /// Request permission Bluetooth (works for Android 6–14+)
  static Future<bool> requestBluetoothPermissions() async {
    if (!Platform.isAndroid) return true;

    // Coba Android 12+ permissions dulu (BLUETOOTH_CONNECT + BLUETOOTH_SCAN)
    final newStatuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();

    final newGranted =
        (newStatuses[Permission.bluetoothConnect]?.isGranted ?? false) &&
            (newStatuses[Permission.bluetoothScan]?.isGranted ?? false);

    if (newGranted) return true;

    // Fallback legacy HANYA untuk Android 6–11 — Android 12+ tidak boleh
    // dimintai ACCESS_FINE_LOCATION hanya demi Bluetooth.
    final sdk = await androidSdkInt();
    if (sdk == null || sdk >= 31) return false;

    final oldStatuses = await [
      Permission.bluetooth,
      Permission.location,
    ].request();

    return (oldStatuses[Permission.bluetooth]?.isGranted ?? false);
  }

  /// Cek apakah Bluetooth permission sudah granted
  static Future<bool> hasBluetoothPermissions() async {
    if (!Platform.isAndroid) return true;

    // Android 12+
    if (await Permission.bluetoothConnect.isGranted &&
        await Permission.bluetoothScan.isGranted) {
      return true;
    }
    // Android 6–11
    if (await Permission.bluetooth.isGranted) return true;

    return false;
  }

  /// Request permission storage/foto untuk image picker
  /// Bekerja di Android 6–14+ tanpa perlu deteksi versi
  static Future<PermissionStatus> requestStoragePermissions() async {
    if (!Platform.isAndroid) return PermissionStatus.granted;

    // Android 13+: Permission.photos (READ_MEDIA_IMAGES)
    final photosStatus = await Permission.photos.request();
    if (photosStatus.isGranted || photosStatus.isLimited) {
      return PermissionStatus.granted;
    }

    // Android 6–12: Permission.storage (READ_EXTERNAL_STORAGE)
    final storageStatus = await Permission.storage.request();
    if (storageStatus.isGranted) return PermissionStatus.granted;

    // Return status yang paling informatif
    if (photosStatus.isPermanentlyDenied || storageStatus.isPermanentlyDenied) {
      return PermissionStatus.permanentlyDenied;
    }
    return PermissionStatus.denied;
  }

  /// Cek apakah storage/photo sudah granted (tanpa meminta)
  static Future<bool> hasStoragePermissions() async {
    if (!Platform.isAndroid) return true;

    // Cek photos permission (Android 13+)
    final photosStatus = await Permission.photos.status;
    if (photosStatus.isGranted || photosStatus.isLimited) return true;

    // Cek storage permission (Android 6–12)
    final storageStatus = await Permission.storage.status;
    if (storageStatus.isGranted) return true;

    return false;
  }

  /// Cek apakah permission permanently denied
  static Future<bool> isStoragePermissionPermanentlyDenied() async {
    if (!Platform.isAndroid) return false;

    return await Permission.photos.isPermanentlyDenied ||
        await Permission.storage.isPermanentlyDenied;
  }

  /// Request permission untuk akses file/dokumen (PDF)
  /// Android 13+: pakai system document picker — tidak perlu permission
  /// Android 6–12: butuh READ_EXTERNAL_STORAGE
  static Future<bool> requestFilePermissions() async {
    if (!Platform.isAndroid) return true;

    // Cek apakah sudah punya storage permission (Android 6–12)
    final storageStatus = await Permission.storage.status;
    if (storageStatus.isGranted) return true;

    // Coba request storage (works on Android 6–12)
    final requested = await Permission.storage.request();
    if (requested.isGranted) return true;

    // Android 13+: system document picker tidak butuh permission
    // Jika storage denied tapi photos granted, system picker tetap bisa dipakai
    final photosStatus = await Permission.photos.status;
    if (photosStatus.isGranted || photosStatus.isLimited) return true;

    // Android 13+ tanpa permission apapun → system picker masih bisa dipakai
    // file_picker menggunakan ACTION_OPEN_DOCUMENT yang tidak butuh permission
    return true;
  }

  /// Request izin notifikasi (Android 13+ / POST_NOTIFICATIONS).
  /// Diperlukan agar notifikasi foreground service (print service) tampil.
  /// Di Android < 13 selalu granted.
  static Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;

    final status = await Permission.notification.request();
    return status.isGranted;
  }

  /// Buka settings app untuk user grant permission secara manual
  static Future<void> openPermissionSettings() async {
    await openAppSettings();
  }
}
