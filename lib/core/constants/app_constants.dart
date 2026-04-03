class AppConstants {
  // App
  static const String appName = 'Thermal Printer';
  static const String appVersion = '1.0.0';

  // WiFi defaults
  static const int defaultWifiPort = 9100;
  static const int connectionTimeoutSec = 10;

  // Paper sizes
  static const int charsPerLine58mm = 32;
  static const int charsPerLine80mm = 48;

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
