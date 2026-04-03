import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../services/deep_link_service.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/screens/connection_screen.dart';
import '../../printer/builders/receipt_builder.dart';
import '../../printer/providers/printer_provider.dart';
import '../../printer/screens/print_receipt_screen.dart';
import '../../printer/screens/print_text_screen.dart';
import '../../printer/screens/print_image_screen.dart';
import '../../printer/screens/print_label_screen.dart';
import '../../printer/screens/print_pdf_screen.dart';
import '../../settings/screens/settings_screen.dart';
import 'deep_link_popup_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription? _intentSub;
  final DeepLinkService _deepLinkService = DeepLinkService();

  @override
  void initState() {
    super.initState();
    _initSharingIntent();
    _initDeepLink();
    _loadSavedPrinters();
  }

  void _loadSavedPrinters() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ConnectionProvider>().loadSavedPrinters();
    });
  }

  void _initSharingIntent() {
    // Tangani share intent ketika app sedang berjalan
    _intentSub = ReceiveSharingIntent.instance
        .getMediaStream()
        .listen(_handleSharedMedia, onError: (_) {});

    // Tangani share intent ketika app dibuka dari intent (cold start)
    ReceiveSharingIntent.instance.getInitialMedia().then((value) {
      if (value.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleSharedMedia(value);
        });
      }
      ReceiveSharingIntent.instance.reset();
    });

    // Auto-reconnect ke printer terakhir saat app dibuka
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ConnectionProvider>().tryAutoReconnect();
    });
  }

  void _handleSharedMedia(List<SharedMediaFile> files) {
    if (!mounted || files.isEmpty) return;

    final file = files.first;
    final path = file.path.toLowerCase();

    // Buka layar cetak gambar — langsung tanpa cek koneksi printer
    // (PrintImageScreen akan tampilkan tombol "Hubungkan Printer" jika belum konek)
    if (file.type == SharedMediaType.image ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.png') ||
        path.endsWith('.bmp') ||
        path.endsWith('.webp')) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PrintImageScreen(initialImagePath: file.path),
        ),
      );
    }
  }

  /// Inisialisasi Deep Link untuk menerima print request dari KasirToko
  void _initDeepLink() {
    _deepLinkService.init(
      onPrintRequest: (String text, String? charset) {
        _handleDeepLinkPrint(text, charset);
      },
    );
  }

  void _goToSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  /// Handle print request dari KasirToko via Deep Link
  Future<void> _handleDeepLinkPrint(String text, String? charset) async {
    debugPrint('[HomeScreen] Received print from KasirToko');
    
    // Tampilkan popup dialog untuk print (mirip RawBT)
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => DeepLinkPopupDialog(
          strukText: text,
          charset: charset,
        ),
      );
    }
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    _deepLinkService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Print Everywhere'),
        actions: [
          Consumer<ThemeProvider>(
            builder: (_, tp, __) => IconButton(
              icon: Icon(
                tp.themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : tp.themeMode == ThemeMode.light
                        ? Icons.light_mode
                        : Icons.brightness_auto,
              ),
              onPressed: () => tp.toggle(),
              tooltip: tp.themeMode == ThemeMode.dark
                  ? 'Mode Gelap'
                  : tp.themeMode == ThemeMode.light
                      ? 'Mode Terang'
                      : 'Ikut Sistem',
            ),
          ),
          Consumer<ConnectionProvider>(
            builder: (_, provider, __) => IconButton(
              icon: Icon(
                Icons.print,
                color: provider.isConnected ? Colors.green : Colors.grey,
              ),
              onPressed: () => _goToConnection(context),
              tooltip: provider.isConnected
                  ? 'Terhubung: ${provider.activePrinter?.name}'
                  : 'Belum terhubung',
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _goToSettings,
            tooltip: 'Settings',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildPrinterStatus(context),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildConnectCard(context),
                  const SizedBox(height: 24),
                  _buildPrintMenuSection(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrinterStatus(BuildContext context) {
    return Consumer<ConnectionProvider>(
      builder: (_, provider, __) {
        // Banner "menghubungkan ulang..." saat auto-reconnect berlangsung
        if (provider.isReconnecting) {
          return Container(
            width: double.infinity,
            color: Colors.orange.shade600,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Menghubungkan ke ${provider.reconnectingName}...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        if (!provider.isConnected) return const SizedBox.shrink();

        final printer = provider.activePrinter!;
        return Container(
          width: double.infinity,
          color: Colors.green.shade600,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${printer.name} · ${printer.connectionTypeLabel} · ${printer.paperWidthLabel}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                ),
              ),
              TextButton(
                onPressed: () => provider.disconnect(),
                style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: const Text('Putus', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildConnectCard(BuildContext context) {
    return Consumer<ConnectionProvider>(
      builder: (_, provider, __) {
        if (provider.isConnected) {
          return Card(
            color: Colors.green.shade50,
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.print, color: Colors.white),
              ),
              title: Text(
                provider.activePrinter?.name ?? 'Printer',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${provider.activePrinter?.connectionTypeLabel} · ${provider.activePrinter?.address}',
              ),
              trailing: OutlinedButton(
                onPressed: () => _goToConnection(context),
                child: const Text('Ganti'),
              ),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.print_disabled, color: Colors.grey),
                    const SizedBox(width: 8),
                    Text(
                      'Belum ada printer',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Hubungkan ke printer thermal via Bluetooth, WiFi, atau USB untuk mulai mencetak.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => _goToConnection(context),
                  icon: const Icon(Icons.add_link),
                  label: const Text('Hubungkan Printer'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPrintMenuSection(BuildContext context) {
    return Consumer<ConnectionProvider>(
      builder: (_, provider, __) {
        final enabled = provider.isConnected;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cetak',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.2,
              children: [
                _buildMenuCard(
                  context,
                  icon: Icons.receipt_long,
                  label: 'Struk',
                  subtitle: 'Cetak struk belanja',
                  color: Colors.blue,
                  enabled: enabled,
                  onTap: () => _navigate(context, const PrintReceiptScreen()),
                ),
                _buildMenuCard(
                  context,
                  icon: Icons.text_fields,
                  label: 'Teks',
                  subtitle: 'Cetak teks bebas',
                  color: Colors.purple,
                  enabled: enabled,
                  onTap: () => _navigate(context, const PrintTextScreen()),
                ),
                _buildMenuCard(
                  context,
                  icon: Icons.image,
                  label: 'Gambar',
                  subtitle: 'Cetak gambar/logo',
                  color: Colors.orange,
                  enabled: enabled,
                  onTap: () => _navigate(context, const PrintImageScreen()),
                ),
                _buildMenuCard(
                  context,
                  icon: Icons.qr_code_2,
                  label: 'Label/Barcode',
                  subtitle: 'Barcode & QR Code',
                  color: Colors.teal,
                  enabled: enabled,
                  onTap: () => _navigate(context, const PrintLabelScreen()),
                ),
                _buildMenuCard(
                  context,
                  icon: Icons.picture_as_pdf,
                  label: 'PDF',
                  subtitle: 'Cetak file PDF',
                  color: Colors.indigo,
                  enabled: enabled,
                  onTap: () => _navigate(context, const PrintPdfScreen()),
                ),
              ],
            ),
            if (!enabled) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.amber.shade700, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Hubungkan printer terlebih dahulu untuk mulai mencetak.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String subtitle,
    required Color color,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : () => _showNotConnectedSnack(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor:
                    enabled ? color.withValues(alpha: 0.15) : Colors.grey.shade100,
                child: Icon(icon,
                    color: enabled ? color : Colors.grey.shade400, size: 22),
              ),
              const Spacer(),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: enabled ? null : Colors.grey.shade500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: enabled ? Colors.grey.shade600 : Colors.grey.shade400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _goToConnection(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ConnectionScreen()),
    );
  }

  void _navigate(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _showNotConnectedSnack(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Hubungkan printer terlebih dahulu'),
        action: SnackBarAction(
          label: 'Hubungkan',
          onPressed: () => _goToConnection(context),
        ),
      ),
    );
  }
}
