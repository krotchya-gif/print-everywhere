# Background Print Service Implementation

## 🎯 Fitur Baru: Print Tanpa Buka Aplikasi

Aplikasi sekarang mendukung **background print service** yang memungkinkan print tanpa harus membuka aplikasi terlebih dahulu - mirip seperti RawBT.

---

## 📱 Cara Kerja

```
KasirToko / Aplikasi Lain
         │
         ▼
    Deep Link / Share
         │
         ▼
┌─────────────────────┐
│ Foreground Service  │ ◄─── Berjalan terus di background
│ (Notification aktif)│
└──────────┬──────────┘
           │
           ▼
┌─────────────────────┐
│ System Alert Dialog │ ◄─── Muncul di atas aplikasi lain
│ (Popup print)       │
└──────────┬──────────┘
           │
           ▼
      Print ke Printer
```

---

## 🚀 Cara Build

### 1. Install Dependencies
```bash
cd /path/to/print-everywhere
flutter pub get
```

### 2. Build APK
```bash
# Via script
./build.sh

# Atau manual
flutter build apk --release
```

### 3. Install ke HP
```bash
flutter install
```

---

## 📋 Cara Penggunaan

### Aktivasi Print Service

1. **Buka aplikasi Print Everywhere**
2. **Hubungkan printer** (Bluetooth/WiFi/USB) - sekali saja
3. **Tap ikon Settings** (pojok kanan atas)
4. **Aktifkan toggle** "Run as a print service"
5. **Berikan izin** "Tampilkan di atas aplikasi lain" jika diminta

### Penggunaan dengan KasirToko

1. Buka **KasirToko** → Pengaturan → Aplikasi Printer Mobile
2. Pilih **"Aplikasi Custom (myprinter)"**
3. Simpan pengaturan
4. Saat transaksi selesai, tombol cetak akan:
   - Memunculkan **System Alert Dialog** (popup kecil)
   - Tidak perlu buka Print Everywhere!

### Penggunaan dengan Share Intent

1. Dari aplikasi lain (Gallery, Browser, dll), pilih **Share**
2. Pilih **Print Everywhere**
3. Dialog popup akan muncul untuk konfirmasi print

---

## 🔧 File yang Ditambahkan/Dimodifikasi

### Native Android (Kotlin)
```
android/app/src/main/kotlin/com/example/thermal_printer_app/
├── MainActivity.kt              # ← Modified: MethodChannel handler
├── PrintForegroundService.kt    # ← NEW: Foreground service
└── SystemAlertService.kt        # ← NEW: System alert dialog
```

### Flutter (Dart)
```
lib/
├── services/
│   └── background_print_service.dart    # ← NEW: Service wrapper
├── features/
│   └── settings/
│       └── screens/
│           └── settings_screen.dart     # ← NEW: Settings UI
└── features/home/screens/home_screen.dart  # ← Modified: Settings button
```

### Konfigurasi
```
android/app/src/main/AndroidManifest.xml  # ← Modified: Permissions & services
pubspec.yaml                              # ← Modified: Dependencies
```

---

## 📦 Dependencies Baru

```yaml
dependencies:
  # Background Service
  flutter_background_service: ^5.1.0
  flutter_background_service_android: ^5.1.0
  
  # System Alert Window
  system_alert_window: ^2.0.4
```

---

## 🔐 Permissions Baru

Tambahan di `AndroidManifest.xml`:

```xml
<!-- Foreground Service -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
<uses-permission android:name="android.permission.WAKE_LOCK" />

<!-- System Alert Window -->
<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />

<!-- Notification -->
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
```

---

## ⚠️ Catatan Penting

### 1. Overlay Permission
- Android 6+ memerlukan izin khusus untuk menampilkan dialog di atas aplikasi lain
- User akan diminta untuk mengaktifkan **"Tampilkan di atas aplikasi lain"** di pengaturan

### 2. Battery Optimization
- Beberapa OEM (Xiaomi, Samsung, Oppo) mungkin membatasi background service
- User perlu menonaktifkan battery optimization untuk Print Everywhere

### 3. Foreground Notification
- Service akan menampilkan notifikasi persistent saat aktif
- Ini adalah requirement Android untuk foreground service

---

## 🐛 Troubleshooting

### Service tidak berjalan
```bash
# Cek log
adb logcat -s PrintForegroundService:SystemAlertService:D
```

### Dialog tidak muncul
1. Cek izin "Tampilkan di atas aplikasi lain"
2. Cek log dengan `adb logcat`
3. Pastikan printer sudah tersimpan

### Notification tidak muncul (Android 13+)
Pastikan izin POST_NOTIFICATIONS diberikan di pengaturan aplikasi.

---

## 📊 Perbandingan dengan RawBT

| Fitur | RawBT | Print Everywhere (Baru) |
|-------|-------|------------------------|
| Print tanpa buka app | ✅ | ✅ |
| System Alert Dialog | ✅ | ✅ |
| Muncul di Print Settings Android | ✅ | ❌ (bisa ditambahkan) |
| Foreground Service | ✅ | ✅ |
| Multi-printer support | ✅ | ✅ |

---

## 🔮 Pengembangan Selanjutnya

Untuk mencapai fitur penuh seperti RawBT:

1. **Android PrintService API** - Daftarkan ke sistem Android Print Framework
2. **Auto-connect improvement** - Connect otomatis saat printer terdeteksi
3. **Print queue** - Antrian print untuk multiple request
4. **Plugin system** - Support lebih banyak protokol printer

---

**Build Success! 🎉**
