# Print Everywhere

Aplikasi Android untuk mencetak ke **thermal printer** via Bluetooth, WiFi, atau USB OTG —
dengan **Background Print Service**: cetak struk dari aplikasi lain (KasirToko / share intent)
**tanpa membuka aplikasi**, mirip RawBT.

## 🎯 Status

| Komponen | Status |
|---|---|
| Build APK release | ✅ signed (`com.printeverywhere.app`) |
| Background Print Service | ✅ end-to-end (deep link + overlay + native BT) |
| Dithering | ✅ 9 algoritma (termasuk JJN & Stucki) |
| Quality gate | ✅ `flutter analyze` bersih · 78 test lulus (lokal) |
| CI | ✅ GitHub Actions — format + analyze + test |
| Roadmap | ✅ Sprint 1–6 selesai (lihat `docs/TODO.md` lokal) |

## ✨ Fitur Utama

- **Jenis cetak**: struk, teks, gambar (9 dithering + preview hasil asli), label/barcode/QR, PDF (auto-crop whitespace).
- **Koneksi**: Bluetooth SPP, WiFi/TCP 9100, USB OTG — auto-reconnect + antrean print saat koneksi putus.
- **Background service**: notifikasi persistent dengan quick actions *Cetak ulang* & *Matikan*; overlay dialog print di atas aplikasi lain.
- **Integrasi KasirToko**: `myprinter://print?...` dan template struk `myprinter://tpl?name=...&field=...`.
- **Opsi cetak global**: multi-copy (1–20), mode hemat kertas, logo raster struk, custom init/reset ESC/POS per printer.
- **Riwayat cetak** 50 job terakhir · in-app update checker (sideload) · file log rotatif untuk debug lapangan.

Detail lengkap: lihat `docs/ARCHITECTURE.md` di lokal.

## 🚀 Mulai Cepat

```bash
flutter pub get
./build.sh            # analyze + test + build release (--split untuk per-ABI)
flutter install       # atau salin APK manual ke HP
```

Panduan build & signing: `docs/BUILDING.md` ·
Panduan penggunaan: `docs/USER_GUIDE.md` (folder `docs/` bersifat lokal)

## 🏗️ Struktur Proyek

```
lib/
├── main.dart                     # Entry point + bootstrap (logger, settings)
├── core/                         # Konstanta, tema, permission helper
├── services/                     # Coordinator antrean print, riwayat,
│                                 # settings global, update checker, logger
└── features/
    ├── connection/               # PrinterTransport (abstraksi) + BT/WiFi/USB
    ├── home/                     # HomeScreen + popup dialog deep link
    ├── printer/                  # ReceiptBuilder, ImageProcessor, PrinterService,
    │                             # layar cetak, riwayat
    └── settings/                 # Toggle service, opsi cetak, template, hex editor
android/.../kotlin/com/printeverywhere/app/
├── MainActivity.kt               # MethodChannel/EventChannel handler
├── PrintForegroundService.kt     # FGS connectedDevice + quick actions
├── SystemAlertService.kt         # Overlay dialog print
├── DeepLinkTrampolineActivity.kt # myprinter:// tanpa buka app
└── PrintNativeEngine.kt          # Kirim BT langsung tanpa Flutter
```

## 📚 Dokumentasi

Dokumentasi lengkap dikelola **lokal** di folder `docs/` (tidak dipublikasikan di repo):

| File | Isi |
|---|---|
| `docs/USER_GUIDE.md` | Panduan user: aktivasi service, integrasi KasirToko, troubleshooting izin |
| `docs/ARCHITECTURE.md` | Arsitektur teknis, alur deep link E2E, pipeline cetak/gambar/charset |
| `docs/BUILDING.md` | Build, signing/keystore, quality gate, troubleshooting Gradle |
| `docs/TODO.md` | Roadmap sprint & status progres |
| `test/` | 78 unit & widget test (`flutter test`) — juga lokal saja |

Catatan patch plugin vendored: `packages/flutter_bluetooth_serial/README.patch.md`.

## 📝 Changelog

### Agustus 2026 — Release Readiness (Sprint 1–6)
- Charset/UTF-8 benar per printer (`utf-8`/`cp437`/`cp850`/`gbk`)
- Background print E2E: deep link tidak membuka app saat service aktif;
  antrean persist + retry otomatis saat koneksi pulih
- Fix crash native (FGS null-intent restart, background start, FGS type
  `connectedDevice`/`specialUse`)
- ⚠️ `applicationId` berubah → `com.printeverywhere.app` (scheme `myprinter://` tetap sama)
- Keamanan: receiver NOT_EXPORTED, broadcast `setPackage()`, VIEW filter dibatasi
- Pipeline cetak baru: chunked send + progress nyata, retry+auto-reconnect, multi-copy,
  init/reset ESC/POS kustom, logo raster `GS v 0`, hemat kertas, template struk
- UX: preview struk, riwayat cetak, batch share multi-gambar/PDF, dark mode audit,
  quick actions notifikasi
- Infra: adaptive icon + splash native, file logger rotatif, update checker sideload,
  lint ketat, CI, **78 test**

### April 2026 — Background Print Service
- Foreground service + system alert dialog (native Kotlin, tanpa plugin pihak ketiga)
- Settings screen toggle service

### Maret 2026 — Rilis Awal
- 9 algoritma dithering, deep link KasirToko, multi-printer storage, auto-crop PDF
