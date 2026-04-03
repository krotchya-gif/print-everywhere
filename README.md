# Print Everywhere

Aplikasi Android untuk mencetak ke thermal printer via Bluetooth, WiFi, atau USB OTG.
Dengan fitur **Background Print Service** - print tanpa buka aplikasi, mirip seperti RawBT!

---

## 🎯 Status Proyek

| Komponen | Status |
|----------|--------|
| **Build APK** | ✅ **BERHASIL** (69 MB) |
| **Dithering Algorithms** | ✅ **9 Algoritma** (termasuk JJN & Stucki) |
| **Deep Link (KasirToko)** | ✅ **SELESAI** (Dialog popup, multi-printer) |
| **Background Print Service** | ✅ **SELESAI** (Print tanpa buka aplikasi!) |
| **Responsive UI** | ✅ **FIXED** (Bottom sheet SafeArea) |
| **Auto-crop PDF** | ✅ **SELESAI** (Hapus whitespace A4) |

---

## 🆕 Fitur Baru (April 2026)

### Background Print Service ⭐⭐⭐ BARU!
**Print tanpa buka aplikasi!** Seperti RawBT, printer tetap siap sedia meski aplikasi ditutup.

**Cara Kerja:**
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

**Cara Aktivasi:**
1. Buka Print Everywhere → **Settings** (ikon gear)
2. Aktifkan toggle **"Run as a print service"**
3. Berikan izin **"Tampilkan di atas aplikasi lain"**
4. Service akan berjalan dengan notifikasi persistent
5. Print dari aplikasi mana pun tanpa buka Print Everywhere!

**Keuntungan:**
- ✅ **Tidak perlu buka aplikasi** untuk print
- ✅ **System Alert Dialog** - popup di atas aplikasi lain
- ✅ **Works with KasirToko** - integrasi seamless
- ✅ **Share Intent support** - print dari gallery, browser, dll
- ✅ **Foreground service** - tetap berjalan meski app ditutup
- ✅ **Auto-connect** ke printer default

---

### 9 Algoritma Dithering

Semua algoritma tersedia di menu **Cetak Gambar** dan **Cetak PDF**:

| Algoritma | Rekomendasi Penggunaan |
|-----------|------------------------|
| **Jarvis-Judice-Ninke** ⭐ | Teks struk (paling tajam) |
| **Stucki** ⭐ | Grain halus untuk logo |
| Floyd-Steinberg | Foto & gradien |
| Atkinson | Logo & ikon |
| Burkes | Variasi Floyd-Steinberg |
| Sierra | Radius lebar |
| Bayer Matrix | Pola dot artistik |
| Sketch | Efek gambar tangan |
| Black & White | Barcode/QR (threshold) |

---

### 🔗 Integrasi KasirToko (Deep Link)

Print Everywhere terintegrasi dengan **KasirToko** (Web POS) via Deep Link!

**Format URL:** `myprinter://print?charset=utf-8&text=STRUK_ENCODED`

**Cara Pakai dengan Background Service:**
1. Aktifkan **Background Print Service** di Settings
2. Buka **KasirToko** → Pengaturan → Aplikasi Printer Mobile
3. Pilih **"Aplikasi Custom (myprinter)"**
4. Saat transaksi selesai → klik **Cetak**
5. **Dialog popup** muncul otomatis (tidak perlu buka app!)
6. Klik **PRINT** → Selesai

---

## 📱 Build APK

### Quick Build

```bash
# macOS/Linux
export PATH="/Users/nearhidayana/Documents/flutter/bin:$PATH"
cd /Users/nearhidayana/Desktop/PROJECT/print-everywhere
flutter build apk --release

# Windows
cd C:\Users\H\Desktop\print-everywhere-main
set PATH=C:\flutter\bin;%PATH%
flutter build apk --release
```

**Output:**
- `build/app/outputs/flutter-apk/app-release.apk` (69 MB) - Universal
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (26 MB) - ARM64 only

### Build Script

```bash
# Gunakan script yang sudah disediakan
./build.sh
```

---

## 🏗️ Arsitektur

```
lib/
├── main.dart                              # Entry point
├── core/
│   ├── constants/app_constants.dart
│   ├── providers/theme_provider.dart
│   └── utils/permission_helper.dart
├── services/
│   ├── deep_link_service.dart             # 🔗 Deep Link handler
│   └── background_print_service.dart      # 🆕 Background service wrapper
└── features/
    ├── connection/
    │   ├── models/printer_device.dart
    │   ├── providers/connection_provider.dart
│   │   ├── screens/connection_screen.dart
    │   └── services/
    │       ├── bluetooth_service.dart
    │       ├── wifi_service.dart
    │       └── usb_service.dart
    ├── home/
    │   └── screens/
    │       ├── home_screen.dart           # Integration & routing
    │       └── deep_link_popup_dialog.dart
    ├── printer/
    │   ├── builders/receipt_builder.dart
    │   ├── providers/printer_provider.dart
    │   ├── screens/
    │   │   ├── print_receipt_screen.dart
    │   │   ├── print_text_screen.dart
    │   │   ├── print_image_screen.dart
    │   │   ├── print_label_screen.dart
    │   │   └── print_pdf_screen.dart
    │   ├── services/printer_service.dart
    │   └── utils/image_processor.dart
    └── settings/
        └── screens/
            └── settings_screen.dart       # 🆕 Settings & service toggle

android/app/src/main/kotlin/.../
├── MainActivity.kt                        # MethodChannel handler
├── PrintForegroundService.kt              # 🆕 Foreground service
└── SystemAlertService.kt                  # 🆕 System alert dialog
```

---

## 📋 Fitur Utama

### Jenis Cetak
| Fitur | Keterangan |
|-------|------------|
| **Struk** | Struk belanja: item, qty, harga, subtotal, diskon, pajak, total |
| **Teks** | Teks bebas dengan pilihan alignment, ukuran, bold, underline |
| **Gambar** | Gambar/screenshot dari galeri, kamera, atau share dari app lain |
| **Label / Barcode** | Barcode Code128/EAN13/EAN8/Code39/UPC-A dan QR Code |
| **PDF** | Render halaman PDF dengan auto-crop whitespace, preview dithering, 9 algoritma |

### Koneksi
| Tipe | Keterangan |
|------|------------|
| **Bluetooth Classic (SPP)** | Otomatis request permission, reflection fallback Android 9+ |
| **WiFi (TCP)** | Socket TCP port 9100 (default) |
| **USB OTG** | Deteksi otomatis, request izin saat connect |

### Background Service
| Fitur | Keterangan |
|-------|------------|
| **Foreground Service** | Berjalan terus dengan notifikasi persistent |
| **System Alert Window** | Dialog popup di atas aplikasi lain |
| **Auto-connect** | Connect otomatis ke printer default |
| **Deep Link** | Handle print request dari KasirToko |
| **Share Intent** | Terima share dari aplikasi lain |

---

## 🚀 Cara Install ke HP

### Via Flutter:
```bash
flutter install
```

### Manual:
1. Copy `build/app/outputs/flutter-apk/app-release.apk` ke HP
2. Install file APK
3. Izinkan "Unknown Sources"

---

## 📝 Changelog

### April 2026 - Background Print Service Release
- ✅ **Background Print Service** - Print tanpa buka aplikasi
- ✅ **System Alert Dialog** - Popup di atas aplikasi lain
- ✅ **Foreground Service** - Service berjalan terus di background
- ✅ **Settings Screen** - Toggle untuk aktif/nonaktifkan service
- ✅ **Native Android Services** (Kotlin):
  - `PrintForegroundService.kt` - Foreground service
  - `SystemAlertService.kt` - System alert dialog
- ✅ **Build APK berhasil** (69 MB)

### Maret 2026
- ✅ Implementasi 9 algoritma dithering (tambah JJN & Stucki)
- ✅ Deep Link integration dengan KasirToko (dialog popup, multi-printer)
- ✅ Auto-crop whitespace untuk PDF struk (hapus margin kosong A4)
- ✅ Simpan multiple printer ke SharedPreferences
- ✅ Fix bottom sheet responsive (SafeArea + ScrollView)
- ✅ Fix JCenter deprecated (ganti ke MavenCentral)

---

## 📚 Dokumentasi Tambahan

- [BACKGROUND_SERVICE_GUIDE.md](BACKGROUND_SERVICE_GUIDE.md) - Detail implementasi Background Print Service
- [BUILD_GUIDE.md](BUILD_GUIDE.md) - Panduan build yang lebih detail

---

**Ready to Print! 🖨️**
