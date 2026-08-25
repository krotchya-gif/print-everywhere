import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:usb_serial/usb_serial.dart';
import '../providers/connection_provider.dart' hide ConnectionState;
import '../providers/connection_provider.dart' as cp;
import '../models/printer_device.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/permission_helper.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _ipController = TextEditingController();
  final _portController =
      TextEditingController(text: AppConstants.defaultWifiPort.toString());
  PrinterWidth _selectedWidth = PrinterWidth.mm58;

  // Bluetooth state
  bool _btEnabled = true;
  bool _btPermissionDenied = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);

    // Cek Bluetooth & scan otomatis saat pertama buka
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndInitBluetooth();
      _prefillPaperWidth();
    });
  }

  /// Prefill lebar kertas dari printer aktif/tersimpan —
  /// jangan tanya user tiap kali (B5).
  void _prefillPaperWidth() {
    final conn = context.read<ConnectionProvider>();
    final width = conn.activePrinter?.paperWidth ??
        (conn.savedPrinters.isNotEmpty
            ? conn.savedPrinters.first.paperWidth
            : null);
    if (width != null && width != _selectedWidth && mounted) {
      setState(() => _selectedWidth = width);
    }
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) return;
    if (_tabController.index == 0) {
      _checkAndInitBluetooth();
    } else if (_tabController.index == 2) {
      context.read<ConnectionProvider>().scanUsbDevices();
    }
  }

  /// Tampilkan dialog penjelasan sebelum meminta izin
  Future<bool> _showRationaleDialog({
    required IconData icon,
    required String title,
    required String message,
  }) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            icon: Icon(icon, size: 40),
            title: Text(title, textAlign: TextAlign.center),
            content: Text(message, textAlign: TextAlign.center),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Nanti'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Izinkan'),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// Cek apakah Bluetooth aktif & permission granted, lalu scan
  Future<void> _checkAndInitBluetooth() async {
    if (!mounted) return;

    // Cek apakah permission sudah diberikan
    final hasPermission = await PermissionHelper.hasBluetoothPermissions();
    if (!mounted) return;

    if (!hasPermission) {
      // Tampilkan rationale dialog dulu sebelum minta izin sistem
      final shouldRequest = await _showRationaleDialog(
        icon: Icons.bluetooth,
        title: 'Izin Bluetooth Diperlukan',
        message:
            'Aplikasi membutuhkan akses Bluetooth untuk menemukan dan terhubung ke printer thermal.',
      );
      if (!shouldRequest || !mounted) return;

      // Minta permission ke sistem
      final granted = await PermissionHelper.requestBluetoothPermissions();
      if (!mounted) return;
      if (!granted) {
        setState(() {
          _btPermissionDenied = true;
          _btEnabled = false;
        });
        return;
      }
    }

    setState(() => _btPermissionDenied = false);

    // Cek apakah Bluetooth aktif
    final provider = context.read<ConnectionProvider>();
    final enabled = await provider.checkBluetoothEnabled();
    if (!mounted) return;

    setState(() => _btEnabled = enabled);

    if (enabled) {
      provider.scanBluetoothDevices();
    }
  }

  /// Minta user aktifkan Bluetooth lewat system dialog
  Future<void> _requestEnableBluetooth() async {
    final provider = context.read<ConnectionProvider>();
    await provider.enableBluetooth();
    // Tunggu sebentar lalu cek ulang
    await Future.delayed(const Duration(milliseconds: 800));
    _checkAndInitBluetooth();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hubungkan Printer'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.bluetooth), text: 'Bluetooth'),
            Tab(icon: Icon(Icons.wifi), text: 'WiFi'),
            Tab(icon: Icon(Icons.usb), text: 'USB'),
          ],
        ),
      ),
      body: Consumer<ConnectionProvider>(
        builder: (context, provider, _) {
          return Column(
            children: [
              _buildStatusBanner(provider),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildBluetoothTab(provider),
                    _buildWifiTab(provider),
                    _buildUsbTab(provider),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusBanner(ConnectionProvider provider) {
    if (provider.isConnected && provider.activePrinter != null) {
      return Container(
        width: double.infinity,
        color: Colors.green.shade100,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Terhubung: ${provider.activePrinter!.name}',
                style: const TextStyle(
                    color: Colors.green, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => provider.disconnect(),
              child: const Text('Putus', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
    }

    if (provider.state == cp.ConnectionState.error) {
      return Container(
        width: double.infinity,
        color: Colors.red.shade50,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Koneksi Gagal',
                    style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: Colors.red),
                  onPressed: provider.clearError,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Text(
                provider.errorMessage,
                style: TextStyle(color: Colors.red.shade700, fontSize: 13),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: Text(
                'Tips: Pastikan printer menyala, tidak terhubung ke perangkat lain, dan dalam jangkauan Bluetooth.',
                style: TextStyle(
                    color: Colors.red.shade400,
                    fontSize: 12,
                    fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  // ─── Bluetooth Tab ──────────────────────────────────────────────────────────

  Widget _buildBluetoothTab(ConnectionProvider provider) {
    return RefreshIndicator(
      onRefresh: () => _checkAndInitBluetooth(),
      child: ListView(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        children: [
          _buildPaperWidthSelector(),
          const SizedBox(height: 16),

          // Banner permission ditolak
          if (_btPermissionDenied)
            _buildWarningBanner(
              icon: Icons.lock_outline,
              color: Colors.red,
              message:
                  'Izin Bluetooth ditolak. Buka pengaturan untuk mengizinkan akses Bluetooth.',
              actionLabel: 'Buka Pengaturan',
              onAction: () async {
                await PermissionHelper.openPermissionSettings();
                _checkAndInitBluetooth();
              },
            )
          // Banner Bluetooth tidak aktif
          else if (!_btEnabled)
            _buildWarningBanner(
              icon: Icons.bluetooth_disabled,
              color: Colors.orange,
              message: 'Bluetooth tidak aktif. Aktifkan untuk mencari printer.',
              actionLabel: 'Aktifkan',
              onAction: _requestEnableBluetooth,
            )
          else ...[
            Row(
              children: [
                Text(
                  'Perangkat Tersimpan',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                if (provider.state == cp.ConnectionState.scanning)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => provider.scanBluetoothDevices(),
                    tooltip: 'Refresh',
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (provider.btDevices.isEmpty &&
                provider.state != cp.ConnectionState.scanning)
              _buildEmptyState(
                icon: Icons.bluetooth_disabled,
                message:
                    'Tidak ada perangkat Bluetooth.\nPastikan printer sudah di-pair di Pengaturan HP.',
                onRetry: () => provider.scanBluetoothDevices(),
              )
            else
              ...provider.btDevices.map((d) => _buildBtDeviceCard(d, provider)),
          ],
        ],
      ),
    );
  }

  Widget _buildWarningBanner({
    required IconData icon,
    required Color color,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(backgroundColor: color),
            child: Text(actionLabel, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildBtDeviceCard(
      BluetoothDevice device, ConnectionProvider provider) {
    final isActive = provider.activePrinter?.address == device.address;
    final isConnecting = provider.state == cp.ConnectionState.connecting;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Leading icon
            CircleAvatar(
              radius: 20,
              backgroundColor: isActive
                  ? Colors.green.shade100
                  : Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                Icons.print,
                size: 20,
                color: isActive
                    ? Colors.green
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            // Device name + address — takes all remaining space
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    device.name?.isNotEmpty == true
                        ? device.name!
                        : 'Unknown Device',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(
                    device.address,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Action — hard constrained width
            if (isActive)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Terhubung',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(
                    minWidth: 95, maxWidth: 95, minHeight: 36, maxHeight: 36),
                child: ElevatedButton(
                  onPressed: isConnecting
                      ? null
                      : () => provider.connectBluetooth(device,
                          paperWidth: _selectedWidth),
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: isConnecting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Hubungkan', style: TextStyle(fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── WiFi Tab ───────────────────────────────────────────────────────────────

  Widget _buildWifiTab(ConnectionProvider provider) {
    final isConnecting = provider.state == cp.ConnectionState.connecting;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPaperWidthSelector(),
          const SizedBox(height: 16),

          // Info WiFi
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pastikan HP dan printer terhubung ke jaringan WiFi yang sama.',
                    style: TextStyle(fontSize: 13, color: Colors.blue),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'Alamat Printer',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ipController,
            decoration: InputDecoration(
              labelText: 'IP Address',
              hintText: '192.168.1.100',
              prefixIcon: const Icon(Icons.wifi),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _portController,
            decoration: InputDecoration(
              labelText: 'Port',
              hintText: '9100',
              prefixIcon: const Icon(Icons.numbers),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: isConnecting ? null : _connectWifi,
              icon: isConnecting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.link),
              label: Text(isConnecting ? 'Menghubungkan...' : 'Hubungkan'),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Port default thermal printer adalah 9100',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  void _connectWifi() {
    final host = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ??
        AppConstants.defaultWifiPort;

    if (host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan IP address terlebih dahulu')),
      );
      return;
    }

    context
        .read<ConnectionProvider>()
        .connectWifi(host, port, paperWidth: _selectedWidth);
  }

  // ─── USB Tab ────────────────────────────────────────────────────────────────

  Widget _buildUsbTab(ConnectionProvider provider) {
    return RefreshIndicator(
      onRefresh: () => provider.scanUsbDevices(),
      child: ListView(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        children: [
          _buildPaperWidthSelector(),
          const SizedBox(height: 16),

          // Info USB OTG
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.purple.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.usb, color: Colors.purple, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Hubungkan printer via kabel USB OTG. Izin USB akan diminta otomatis saat menekan "Hubungkan".',
                    style: TextStyle(fontSize: 13, color: Colors.purple),
                  ),
                ),
              ],
            ),
          ),

          Row(
            children: [
              Text(
                'USB Devices',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              if (provider.state == cp.ConnectionState.scanning)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => provider.scanUsbDevices(),
                  tooltip: 'Scan USB',
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (provider.usbDevices.isEmpty &&
              provider.state != cp.ConnectionState.scanning)
            _buildEmptyState(
              icon: Icons.usb_off,
              message:
                  'Tidak ada USB printer terdeteksi.\nPastikan kabel OTG sudah terhubung ke HP.',
              onRetry: () => provider.scanUsbDevices(),
            )
          else
            ...provider.usbDevices.map((d) => _buildUsbDeviceCard(d, provider)),
        ],
      ),
    );
  }

  Widget _buildUsbDeviceCard(UsbDevice device, ConnectionProvider provider) {
    final isConnecting = provider.state == cp.ConnectionState.connecting;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(Icons.usb,
                  size: 20, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    device.productName ?? 'USB Device',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(
                    'VID: ${device.vid} | PID: ${device.pid}',
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(
                  minWidth: 95, maxWidth: 95, minHeight: 36, maxHeight: 36),
              child: ElevatedButton(
                onPressed: isConnecting
                    ? null
                    : () =>
                        provider.connectUsb(device, paperWidth: _selectedWidth),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: isConnecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Hubungkan', style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Shared Widgets ─────────────────────────────────────────────────────────

  Widget _buildPaperWidthSelector() {
    return Row(
      children: [
        Text(
          'Lebar Kertas:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(width: 12),
        SegmentedButton<PrinterWidth>(
          segments: const [
            ButtonSegment(value: PrinterWidth.mm58, label: Text('58mm')),
            ButtonSegment(value: PrinterWidth.mm80, label: Text('80mm')),
          ],
          selected: {_selectedWidth},
          onSelectionChanged: (value) {
            setState(() => _selectedWidth = value.first);
          },
        ),
      ],
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String message,
    required VoidCallback onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 64,
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
