enum ConnectionType { bluetooth, wifi, usb }

enum PrinterWidth { mm58, mm80 }

class PrinterDevice {
  final String id;
  final String name;
  final String address; // MAC / IP:Port / USB port
  final ConnectionType connectionType;
  final PrinterWidth paperWidth;
  bool isConnected;

  /// Perintah ESC/POS kustom (hex) dikirim SEBELUM setiap job print.
  /// Contoh: "1B 40" atau "1B40". Kosong = tidak ada.
  String initCommandsHex;

  /// Perintah ESC/POS kustom (hex) dikirim SETELAH setiap job print.
  /// Contoh: "1D 56 42 00" (cut). Kosong = tidak ada.
  String resetCommandsHex;

  PrinterDevice({
    required this.id,
    required this.name,
    required this.address,
    required this.connectionType,
    this.paperWidth = PrinterWidth.mm58,
    this.isConnected = false,
    this.initCommandsHex = '',
    this.resetCommandsHex = '',
  });

  int get charsPerLine => paperWidth == PrinterWidth.mm58 ? 32 : 48;

  String get connectionTypeLabel {
    switch (connectionType) {
      case ConnectionType.bluetooth:
        return 'Bluetooth';
      case ConnectionType.wifi:
        return 'WiFi';
      case ConnectionType.usb:
        return 'USB';
    }
  }

  String get paperWidthLabel {
    return paperWidth == PrinterWidth.mm58 ? '58mm' : '80mm';
  }

  PrinterDevice copyWith({
    String? id,
    String? name,
    String? address,
    ConnectionType? connectionType,
    PrinterWidth? paperWidth,
    bool? isConnected,
    String? initCommandsHex,
    String? resetCommandsHex,
  }) {
    return PrinterDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      connectionType: connectionType ?? this.connectionType,
      paperWidth: paperWidth ?? this.paperWidth,
      isConnected: isConnected ?? this.isConnected,
      initCommandsHex: initCommandsHex ?? this.initCommandsHex,
      resetCommandsHex: resetCommandsHex ?? this.resetCommandsHex,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'connectionType': connectionType.index,
      'paperWidth': paperWidth.index,
      'isConnected': isConnected,
      'initCommandsHex': initCommandsHex,
      'resetCommandsHex': resetCommandsHex,
    };
  }

  factory PrinterDevice.fromMap(Map<String, dynamic> map) {
    return PrinterDevice(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      address: map['address'] ?? '',
      connectionType: ConnectionType.values[map['connectionType'] ?? 0],
      paperWidth: PrinterWidth.values[map['paperWidth'] ?? 0],
      isConnected: map['isConnected'] ?? false,
      initCommandsHex: map['initCommandsHex'] ?? '',
      resetCommandsHex: map['resetCommandsHex'] ?? '',
    );
  }

  @override
  String toString() {
    return 'PrinterDevice{name: $name, address: $address, type: $connectionTypeLabel, connected: $isConnected}';
  }
}
