import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../services/background_print_service.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';

/// Settings screen untuk mengaktifkan/menonaktifkan Print Service
/// Mirip seperti RawBT - "Run as a print service"
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _bgService = BackgroundPrintService();
  bool _isServiceRunning = false;
  bool _hasOverlayPermission = false;
  bool _isLoading = true;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    _initService();
  }

  Future<void> _initService() async {
    await _bgService.init();
    await _checkStatus();
    
    // Poll status setiap 2 detik
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkStatus();
    });
    
    setState(() => _isLoading = false);
  }

  Future<void> _checkStatus() async {
    final running = await _bgService.isRunning();
    final hasPermission = await _bgService.canDrawOverlays();
    
    if (mounted) {
      setState(() {
        _isServiceRunning = running;
        _hasOverlayPermission = hasPermission;
      });
    }
  }

  Future<void> _toggleService(bool value) async {
    final connProvider = context.read<ConnectionProvider>();
    
    if (value) {
      // Check permission first
      if (!await _bgService.canDrawOverlays()) {
        await _bgService.requestOverlayPermission();
        _showPermissionDialog();
        return;
      }
      
      // Check if there's a saved printer
      if (connProvider.savedPrinters.isEmpty) {
        _showNoPrinterDialog();
        return;
      }
      
      // Use default printer (first saved or active)
      final defaultPrinter = connProvider.activePrinter ?? 
                            connProvider.savedPrinters.first;
      
      final success = await _bgService.startWithSavedPrinter(defaultPrinter);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Print Service aktif'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      await _bgService.stopService();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Print Service dinonaktifkan'),
          ),
        );
      }
    }
    
    await _checkStatus();
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Izin Diperlukan'),
        content: const Text(
          'Print Everywhere membutuhkan izin "Tampilkan di atas aplikasi lain" '
          'untuk menampilkan dialog print saat aplikasi tertutup.\n\n'
          'Silakan aktifkan izin ini di Pengaturan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _bgService.requestOverlayPermission();
            },
            child: const Text('Buka Pengaturan'),
          ),
        ],
      ),
    );
  }

  void _showNoPrinterDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Belum Ada Printer'),
        content: const Text(
          'Anda perlu menyimpan setidaknya satu printer terlebih dahulu '
          'sebelum mengaktifkan Print Service.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _bgService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connProvider = context.watch<ConnectionProvider>();
    final savedPrinters = connProvider.savedPrinters;
    final activePrinter = connProvider.activePrinter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                // Print Service Toggle
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.print,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Run as a print service',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Aktifkan untuk print tanpa buka aplikasi',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _isServiceRunning,
                            onChanged: _toggleService,
                          ),
                        ],
                      ),
                      if (!_hasOverlayPermission) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.warning_amber, color: Colors.orange, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Izin "Tampilkan di atas aplikasi lain" diperlukan',
                                  style: TextStyle(
                                    color: Colors.orange.shade800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Your Printers Section
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Your printers',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                if (savedPrinters.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Belum ada printer tersimpan',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  )
                else
                  ...savedPrinters.map((printer) => _buildPrinterTile(printer, activePrinter)),

                // Add Printer Button
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.add),
                    label: const Text('ADD PRINTER'),
                  ),
                ),

                const Divider(height: 32),

                // Share and Send Section
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'For "Share" and "Send"',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                CheckboxListTile(
                  value: true,
                  onChanged: null,
                  title: const Text('Showing the application logo on the print dialog'),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
    );
  }

  Widget _buildPrinterTile(PrinterDevice printer, PrinterDevice? active) {
    final isActive = active?.address == printer.address;
    
    return ListTile(
      leading: Radio<bool>(
        value: true,
        groupValue: isActive,
        onChanged: (_) {},
      ),
      title: Text(
        printer.name,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(printer.address),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}
