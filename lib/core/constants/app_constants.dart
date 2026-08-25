class AppConstants {
  // App
  static const String appName = 'Thermal Printer';
  static const String appVersion = '1.0.0';

  // WiFi defaults
  static const int defaultWifiPort = 9100;
  static const int connectionTimeoutSec = 10;

  /// Timeout koneksi Bluetooth (auto-reconnect pakai nilai lebih longgar).
  static const int bluetoothConnectTimeoutSec = 12;

  /// Timeout koneksi WiFi/TCP.
  static const int wifiConnectTimeoutSec = 6;

  // Print pipeline
  /// Ukuran potongan pengiriman ke printer (byte) untuk progress bar yang jujur.
  static const int printChunkBytes = 512;

  /// Jeda antar percobaan ulang pengiriman (ms).
  static const int printRetryDelayMs = 400;

  /// Batas entri riwayat print yang disimpan.
  static const int historyMaxEntries = 50;

  /// Batas antrean deep-link print saat printer belum terhubung.
  static const int deepLinkQueueMax = 20;

  /// Usia maksimum antrean deep-link (menit) sebelum dibuang.
  static const int deepLinkQueueMaxAgeMin = 30;

  /// Interval retry antrean deep-link (detik).
  static const int deepLinkQueueRetrySec = 20;

  /// URL manifest pembaruan (JSON {version,url}). Kosong = fitur mati.
  static const String updateCheckUrl = '';

  /// Interval cek pembaruan (jam).
  static const int updateCheckIntervalHours = 24;

  // Paper sizes
  static const int charsPerLine58mm = 32;
  static const int charsPerLine80mm = 48;

  // Paper width dalam piksel printer (thermal 203 dpi)
  static const int paperWidth58Px = 384;
  static const int paperWidth80Px = 576;

  // Image processing
  /// Luminance minimum dianggap putih bersih (skip dithering noise).
  static const int whiteLuminanceThreshold = 240;

  /// Threshold sketch mode (0–255).
  static const int sketchThreshold = 50;

  /// Ukuran matrix Bayer (scale per sisi).
  static const int bayerScale = 16;

  /// Padding auto-crop whitespace (piksel).
  static const int cropPaddingPx = 10;

  // Serial
  static const int defaultBaudRate = 9600;

  // ESC/POS
  static const int defaultDpi = 203;

  // Currency
  static const String currencySymbol = 'Rp';
  static const String currencyLocale = 'id_ID';

  // Receipt defaults
  static const String defaultStoreName = 'Toko Kami';
  static const String defaultFooter = 'Terima kasih!';

  // UI
  static const double cardRadius = 12.0;
  static const double defaultPadding = 16.0;
  static const double smallPadding = 8.0;

  // Connection status
  static const int maxRetries = 3;
}
