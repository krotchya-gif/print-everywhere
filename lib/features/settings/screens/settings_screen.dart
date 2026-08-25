import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/background_print_service.dart';
import '../../../services/print_settings_service.dart';
import '../../../core/utils/permission_helper.dart';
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

    if (mounted) setState(() => _isLoading = false);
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

      // Android 13+: izin notifikasi agar notifikasi FGS tampil.
      // Best-effort — service tetap jalan walau ditolak (notifikasi saja
      // yang tersembunyi).
      await PermissionHelper.requestNotificationPermission();

      // Check if there's a saved printer
      if (connProvider.savedPrinters.isEmpty) {
        _showNoPrinterDialog();
        return;
      }

      // Use default printer (first saved or active)
      final defaultPrinter =
          connProvider.activePrinter ?? connProvider.savedPrinters.first;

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
    // JANGAN dispose BackgroundPrintService di sini — singleton-nya
    // dimiliki app-level (PrintCommandCoordinator), bukan screen ini.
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
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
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
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Aktifkan untuk print tanpa buka aplikasi',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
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
                            color: Colors.orange.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: Colors.orange.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.warning_amber,
                                  color: Colors.orange, size: 20),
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
                  ...savedPrinters.map(
                      (printer) => _buildPrinterTile(printer, activePrinter)),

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

                // ── Opsi Cetak (global) ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Opsi Cetak',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                const SizedBox(height: 8),

                ListenableBuilder(
                  listenable: PrintSettingsService.instance,
                  builder: (context, _) {
                    final s = PrintSettingsService.instance;
                    return Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.copy_all),
                          title: const Text('Jumlah salinan default'),
                          subtitle: Text('${s.copies} salinan'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: s.copies > 1
                                    ? () => s.setCopies(s.copies - 1)
                                    : null,
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: s.copies < 20
                                    ? () => s.setCopies(s.copies + 1)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.save),
                          title: const Text('Mode hemat kertas'),
                          subtitle: const Text('Pangkas baris kosong beruntun'),
                          value: s.paperSaveMode,
                          onChanged: (v) => s.setPaperSaveMode(v),
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.image_outlined),
                          title: const Text('Logo struk'),
                          subtitle: Text(s.logoPath == null
                              ? 'Belum ada logo dipilih'
                              : s.logoPath!.split('/').last),
                          value: s.logoEnabled && s.logoPath != null,
                          onChanged: s.logoPath == null
                              ? null
                              : (v) => s.setLogoEnabled(v),
                        ),
                        ListTile(
                          leading: const Icon(Icons.upload_file),
                          title: const Text('Pilih gambar logo'),
                          onTap: _pickLogoImage,
                        ),
                        ListTile(
                          leading: const Icon(Icons.receipt_long),
                          title: const Text('Template struk (deep link)'),
                          subtitle:
                              Text('${s.templates.length} template tersimpan'),
                          onTap: () => _openTemplateManager(context),
                        ),
                      ],
                    );
                  },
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

                const CheckboxListTile(
                  value: true,
                  onChanged: null,
                  title:
                      Text('Showing the application logo on the print dialog'),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
    );
  }

  Widget _buildPrinterTile(PrinterDevice printer, PrinterDevice? active) {
    final isActive = active?.address == printer.address;

    return ListTile(
      leading: RadioGroup<bool>(
        groupValue: isActive,
        onChanged: (_) {},
        child: const Radio<bool>(value: true),
      ),
      title: Text(
        printer.name,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        printer.initCommandsHex.isEmpty && printer.resetCommandsHex.isEmpty
            ? printer.address
            : '${printer.address} · custom cmd',
      ),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => _editPrinterCommands(printer),
    );
  }

  // ── Editor perintah ESC/POS kustom per printer (C1) ──

  Future<void> _editPrinterCommands(PrinterDevice printer) async {
    final initCtrl = TextEditingController(text: printer.initCommandsHex);
    final resetCtrl = TextEditingController(text: printer.resetCommandsHex);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Perintah kustom — ${printer.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: initCtrl,
              decoration: const InputDecoration(
                labelText: 'Init command (hex)',
                hintText: 'contoh: 1B 40',
                helperText: 'Dikirim sebelum setiap job print',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: resetCtrl,
              decoration: const InputDecoration(
                labelText: 'Reset/cut command (hex)',
                hintText: 'contoh: 1D 56 42 00',
                helperText: 'Dikirim setelah setiap job print',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('SIMPAN'),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    await context.read<ConnectionProvider>().updateSavedPrinter(
          printer.copyWith(
            initCommandsHex: initCtrl.text.trim(),
            resetCommandsHex: resetCtrl.text.trim(),
          ),
        );
  }

  // ── Logo picker (C4) ──

  Future<void> _pickLogoImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    await PrintSettingsService.instance.setLogoPath(picked.path);
    await PrintSettingsService.instance.setLogoEnabled(true);
  }

  // ── Template manager (C3) ──

  void _openTemplateManager(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final s = PrintSettingsService.instance;
        return AnimatedBuilder(
          animation: s,
          builder: (context, _) => SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(
                      'Template Struk',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Deep link: myprinter://tpl?name=NAMA&field=nilai '
                      '(placeholder {{field}} di body)',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.add_circle),
                      onPressed: () => _showTemplateEditor(ctx, null, null),
                    ),
                  ),
                  const Divider(height: 1),
                  ...s.templates.keys.map((name) => ListTile(
                        title: Text(name),
                        subtitle: Text(
                          s.templates[name] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => _showTemplateEditor(
                                  ctx, name, s.templates[name]),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                await s.removeTemplate(name);
                              },
                            ),
                          ],
                        ),
                      )),
                  if (s.templates.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Belum ada template'),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showTemplateEditor(
    BuildContext sheetCtx,
    String? originalName,
    String? body,
  ) async {
    final nameCtrl = TextEditingController(text: originalName ?? '');
    final bodyCtrl = TextEditingController(text: body ?? '');

    final saved = await showDialog<bool>(
      context: sheetCtx,
      builder: (dialogCtx) => AlertDialog(
        title: Text(originalName == null
            ? 'Template baru'
            : 'Edit template "$originalName"'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nama template'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bodyCtrl,
              maxLines: 5,
              minLines: 3,
              decoration: const InputDecoration(
                labelText: 'Isi struk',
                hintText: 'Toko {{toko}}\nTotal {{total}}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('BATAL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('SIMPAN'),
          ),
        ],
      ),
    );

    final name = nameCtrl.text.trim();
    if (saved == true && name.isNotEmpty) {
      final s = PrintSettingsService.instance;
      if (originalName != null && originalName != name) {
        await s.removeTemplate(originalName);
      }
      await s.setTemplate(name, bodyCtrl.text);
    }
  }
}
