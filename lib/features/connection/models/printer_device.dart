enum ConnectionType { bluetooth, wifi, usb }

enum PrinterWidth { mm58, mm80 }

class PrinterDevice {
  final String id;
  final String name;
  final String address; // MAC / IP:Port / USB port
  final ConnectionType connectionType;
  final PrinterWidth paperWidth;
  bool isConnected;

  PrinterDevice({
    required this.id,
    required this.name,
    required this.address,
    required this.connectionType,
    this.paperWidth = PrinterWidth.mm58,
    this.isConnected = false,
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
  }) {
    return PrinterDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      connectionType: connectionType ?? this.connectionType,
      paperWidth: paperWidth ?? this.paperWidth,
      isConnected: isConnected ?? this.isConnected,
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
    );
  }

  @override
  String toString() {
    return 'PrinterDevice{name: $name, address: $address, type: $connectionTypeLabel, connected: $isConnected}';
  }
}
