# Build Guide - Print Everywhere

## Status: ✅ BUILD BERHASIL

**Last Updated:** 4 April 2026  
**APK Output:** `build/app/outputs/flutter-apk/app-release.apk` (69 MB)

---

## Prasyarat Build

### 1. Flutter SDK
- **Lokasi (macOS):** `/Users/nearhidayana/Documents/flutter`
- **Lokasi (Windows):** `C:\flutter`
- **Versi:** 3.41.x (stable)
- **Download:** https://docs.flutter.dev/get-started/install

### 2. Android SDK
- **Lokasi:** Android Studio SDK
- **Via:** Android Studio (sudah terinstall)
- **Komponen yang diperlukan:**
  - Android SDK Platform 33, 34, 35, 36
  - NDK (Side by side) 27.0.12077973
  - CMake 3.22.1
  - Android SDK Build-Tools 35

### 3. Environment Variables

**macOS/Linux:**
```bash
export PATH="/Users/nearhidayana/Documents/flutter/bin:$PATH"
export ANDROID_HOME="$HOME/Library/Android/sdk"
```

**Windows:**
```cmd
set PATH=C:\flutter\bin;%PATH%
set ANDROID_HOME=C:\Users\%USERNAME%\AppData\Local\Android\Sdk
set ANDROID_SDK_ROOT=%ANDROID_HOME%
```

---

## Cara Build

### Quick Build (macOS/Linux)

```bash
cd /Users/nearhidayana/Desktop/PROJECT/print-everywhere
export PATH="/Users/nearhidayana/Documents/flutter/bin:$PATH"
flutter pub get
flutter build apk --release
```

### Quick Build (Windows)

```cmd
cd C:\Users\H\Desktop\print-everywhere-main
set PATH=C:\flutter\bin;%PATH%
flutter pub get
flutter build apk --release
```

### Build dengan Script

```bash
./build.sh
```

---

## Output Build

### Universal APK
- **Lokasi:** `build/app/outputs/flutter-apk/app-release.apk`
- **Ukuran:** ~69 MB
- **Support:** Semua arsitektur (arm64-v8a, armeabi-v7a, x86, x86_64)

### Split APK (Per ABI)
```bash
flutter build apk --release --split-per-abi
```

**Output:**
- `app-arm64-v8a-release.apk` (~26 MB) - Untuk HP modern 64-bit
- `app-armeabi-v7a-release.apk` (~22 MB) - Untuk HP lama 32-bit

### App Bundle (Play Store)
```bash
flutter build appbundle --release
```

---

## 🆕 Fitur: Background Print Service (April 2026)

Print tanpa buka aplikasi - mirip seperti RawBT!

### Cara Kerja
```
┌─────────────┐     ┌─────────────────┐     ┌──────────────┐
│ KasirToko   │────▶│ Foreground      │────▶│ System Alert │
│ / Share     │     │ Service         │     │ Dialog       │
└─────────────┘     └─────────────────┘     └──────┬───────┘
                                                   │
                                            ┌──────▼───────┐
                                            │ Thermal      │
                                            │ Printer      │
                                            └──────────────┘
```

### File Implementasi
```
android/app/src/main/kotlin/com/example/thermal_printer_app/
├── MainActivity.kt                    # +MethodChannel handler
├── PrintForegroundService.kt          # NEW: Foreground service
└── SystemAlertService.kt              # NEW: System alert dialog

lib/
├── services/
│   ├── deep_link_service.dart
│   └── background_print_service.dart  # NEW: Service wrapper
└── features/
    ├── home/screens/home_screen.dart  # +Settings button
    └── settings/screens/
        └── settings_screen.dart       # NEW: Settings UI

android/app/src/main/AndroidManifest.xml
└── +Permissions & services declaration

pubspec.yaml
└── +flutter_background_service, system_alert_window
```

### Permissions Baru
```xml
<!-- Foreground Service -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
<uses-permission android:name="android.permission.WAKE_LOCK" />

<!-- System Alert Window -->
<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
```

---

## 9 Algoritma Dithering ✅

| # | Algoritma | Keterangan |
|---|-----------|------------|
| 1 | Floyd-Steinberg | Error diffusion klasik, terbaik untuk foto |
| 2 | Black & White | Simple threshold, tanpa dithering |
| 3 | Bayer Matrix | Ordered dithering dengan pola dot |
| 4 | Sketch | Edge detection untuk efek gambar tangan |
| 5 | Atkinson | Error diffusion Apple Mac, garis tajam |
| 6 | Burkes | Variasi Floyd-Steinberg, 8 neighbor |
| 7 | Sierra | Error diffusion, radius lebih lebar |
| 8 | **Jarvis-Judice-Ninke** ⭐ | Terbaik untuk teks struk |
| 9 | **Stucki** ⭐ | Grain lebih halus untuk logo |

---

## Deep Link Integration (KasirToko) ✅

**Format URL:** `myprinter://print?charset=utf-8&text=ISI_STRUK_ENCODED`

**Alur dengan Background Service:**
1. Aktifkan Background Print Service di Settings
2. Dari KasirToko, klik tombol Cetak
3. System Alert Dialog muncul otomatis
4. Klik PRINT → Selesai (tidak perlu buka app!)

---

## File yang Dimodifikasi / Ditambahkan (April 2026)

```
android/app/src/main/kotlin/com/example/thermal_printer_app/
├── MainActivity.kt                     # +MethodChannel
├── PrintForegroundService.kt           # NEW
└── SystemAlertService.kt               # NEW

lib/
├── services/
│   └── background_print_service.dart   # NEW
├── features/
│   ├── home/screens/home_screen.dart   # +Settings button
│   └── settings/screens/
│       └── settings_screen.dart        # NEW

android/app/src/main/AndroidManifest.xml
pubspec.yaml
build.sh
BACKGROUND_SERVICE_GUIDE.md
```

---

## Troubleshooting

### Issue: Gradle Timeout / Network Error

**Solusi:**
```bash
# Kill semua Java process
pkill -f java

# Hapus Gradle cache
rm -rf ~/.gradle/caches
rm -rf android/.gradle

# Rebuild
flutter clean
flutter pub get
flutter build apk --release
```

### Issue: Kotlin Compilation Error

**Error:** `Unresolved reference` di PrintForegroundService.kt

**Solusi:** Pastikan icon reference valid:
```kotlin
// Gunakan system icon
.setSmallIcon(android.R.drawable.ic_dialog_info)
```

### Issue: System Alert Window Permission

**Error:** Dialog tidak muncul di atas aplikasi lain

**Solusi:**
1. Buka Settings → Apps → Print Everywhere
2. Advanced → Display over other apps → Allow
3. Atau izin akan diminta otomatis saat aktifkan service

---

## Install APK ke HP

### Via Flutter:
```bash
flutter install
```

### Manual:
1. Copy `build/app/outputs/flutter-apk/app-release.apk` ke HP
2. Install file APK
3. Izinkan "Unknown Sources"

---

## Verifikasi Build

Cek Flutter environment:
```bash
flutter doctor
```

Pastikan semua ✓:
- [✓] Flutter (Channel stable)
- [✓] Android toolchain
- [✓] Android Studio

---

## Changelog Build

### April 2026
- ✅ Background Print Service implementasi
- ✅ System Alert Dialog untuk popup print
- ✅ Foreground Service berjalan terus
- ✅ Settings screen dengan toggle service
- ✅ Build APK berhasil (69 MB)

### Maret 2026
- ✅ 9 algoritma dithering
- ✅ Deep Link integration
- ✅ Multiple printer storage
- ✅ Build APK berhasil (68.6 MB)

---

**Build Success! 🎉**
