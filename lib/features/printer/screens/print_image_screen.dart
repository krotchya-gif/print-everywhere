import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import '../providers/printer_provider.dart';
import '../utils/image_processor.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/screens/connection_screen.dart';
import '../../../core/constants/app_constants.dart';
import '../widgets/print_status_overlay.dart';

class PrintImageScreen extends StatefulWidget {
  const PrintImageScreen({super.key, this.initialImagePath});

  /// Path gambar dari share intent (opsional)
  final String? initialImagePath;

  @override
  State<PrintImageScreen> createState() => _PrintImageScreenState();
}

class _PrintImageScreenState extends State<PrintImageScreen> {
  File? _imageFile;
  img.Image? _sourceImage; // full-res source untuk dicetak
  Uint8List? _previewBytes; // PNG dithered untuk preview
  bool _isLoading = false;
  bool _isGeneratingPreview = false;
  DitheringAlgorithm _selectedAlgorithm = DitheringAlgorithm.floydSteinberg;
  bool _showDithered = true; // toggle original ↔ dithered preview

  /// Map algoritma ke label dan deskripsi UI
  static const Map<DitheringAlgorithm, _AlgorithmInfo> _algorithmInfo = {
    DitheringAlgorithm.floydSteinberg: _AlgorithmInfo(
      label: 'Floyd Steinberg',
      description: 'Error diffusion klasik, terbaik untuk foto & screenshot',
      icon: Icons.photo,
    ),
    DitheringAlgorithm.blackAndWhite: _AlgorithmInfo(
      label: 'Black & White',
      description: 'Simple threshold, tanpa dithering',
      icon: Icons.contrast,
    ),
    DitheringAlgorithm.bayerMatrix: _AlgorithmInfo(
      label: 'Bayer Matrix',
      description: 'Ordered dithering dengan pola dot',
      icon: Icons.grid_on,
    ),
    DitheringAlgorithm.sketch: _AlgorithmInfo(
      label: 'Sketch',
      description: 'Edge detection untuk efek gambar tangan',
      icon: Icons.brush,
    ),
    DitheringAlgorithm.atkinson: _AlgorithmInfo(
      label: 'Atkinson',
      description: 'Error diffusion Apple Mac, garis tajam',
      icon: Icons.branding_watermark,
    ),
    DitheringAlgorithm.burkes: _AlgorithmInfo(
      label: 'Burkes',
      description: 'Variasi Floyd-Steinberg dengan radius lebar',
      icon: Icons.texture,
    ),
    DitheringAlgorithm.sierra: _AlgorithmInfo(
      label: 'Sierra',
      description: 'Error diffusion dengan radius lebih lebar',
      icon: Icons.blur_on,
    ),
    DitheringAlgorithm.jarvisJudiceNinke: _AlgorithmInfo(
      label: 'Jarvis-Judice-Ninke',
      description: 'Terbaik untuk teks struk, lebih tajam dari Floyd-Steinberg',
      icon: Icons.auto_fix_high,
    ),
    DitheringAlgorithm.stucki: _AlgorithmInfo(
      label: 'Stucki',
      description: 'Alternatif JJN, grain lebih halus untuk logo',
      icon: Icons.grain,
    ),
  };

  @override
  void initState() {
    super.initState();
    if (widget.initialImagePath != null) {
      _loadImageFromPath(widget.initialImagePath!);
    }
  }

  // ── Image Loading ────────────────────────────────────────────────────────────

  Future<void> _loadImageFromPath(String path) async {
    final file = File(path);
    if (!await file.exists()) return;

    setState(() {
      _imageFile = file;
      _isLoading = true;
      _previewBytes = null;
    });

    try {
      final bytes = await file.readAsBytes();
      _sourceImage = img.decodeImage(bytes);
      if (_sourceImage != null) _triggerPreview();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat gambar: $e')),
        );
      }
      setState(() => _imageFile = null);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Generate dithered preview di background isolate
  void _triggerPreview() {
    if (_sourceImage == null) return;
    setState(() => _isGeneratingPreview = true);

    final connProvider = context.read<ConnectionProvider>();
    final paperWidth =
        connProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final printWidthPx = paperWidth == PrinterWidth.mm58 ? 384 : 576;

    ImageProcessor.generatePreview(
      source: _sourceImage!,
      printWidthPx: printWidthPx,
      algorithm: _selectedAlgorithm,
    ).then((bytes) {
      if (mounted) {
        setState(() {
          _previewBytes = bytes;
          _isGeneratingPreview = false;
        });
      }
    }).catchError((_) {
      if (mounted) setState(() => _isGeneratingPreview = false);
    });
  }

  // ── Image Picker ─────────────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    final source = await _showSourceDialog();
    if (source == null) return;

    final picker = ImagePicker();
    // Tidak membatasi maxWidth/maxHeight agar resolusi penuh (≥2× lebar cetak)
    final picked = await picker.pickImage(source: source, imageQuality: 95);
    if (picked == null) return;
    await _loadImageFromPath(picked.path);
  }

  Future<ImageSource?> _showSourceDialog() async {
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Ambil Foto'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
  }

  // ── Print ────────────────────────────────────────────────────────────────────

  Future<void> _print() async {
    if (_sourceImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih gambar terlebih dahulu')),
      );
      return;
    }
    await context
        .read<PrinterProvider>()
        .printImage(_sourceImage!, algorithm: _selectedAlgorithm);
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak Gambar')),
      body: Stack(
        children: [
          _buildBody(),
          Consumer<PrinterProvider>(
            builder: (_, provider, __) =>
                PrintStatusOverlay(provider: provider),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    return ListView(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      children: [
        _buildConnectionBanner(),
        const SizedBox(height: 12),
        _buildPreviewArea(),
        if (_imageFile != null) ...[
          const SizedBox(height: 16),
          _buildAlgorithmSelector(),
          const SizedBox(height: 16),
          _buildPrintButton(),
        ] else ...[
          const SizedBox(height: 16),
          _buildTips(),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  // ── Widgets ──────────────────────────────────────────────────────────────────

  Widget _buildConnectionBanner() {
    return Consumer<ConnectionProvider>(
      builder: (_, provider, __) {
        if (provider.isConnected) return const SizedBox.shrink();

        if (provider.isReconnecting) {
          return _Banner(
            color: Colors.orange.shade50,
            borderColor: Colors.orange.shade200,
            child: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Menghubungkan ke ${provider.reconnectingName}...',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          );
        }

        return _Banner(
          color: Colors.amber.shade50,
          borderColor: Colors.amber.shade200,
          child: Row(
            children: [
              Icon(Icons.print_disabled,
                  color: Colors.amber.shade700, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Printer belum terhubung',
                  style: TextStyle(
                      color: Colors.amber.shade800,
                      fontWeight: FontWeight.w500),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ConnectionScreen()),
                ),
                child: const Text('Hubungkan'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPreviewArea() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 280,
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
            width: 2,
          ),
        ),
        child: _imageFile != null
            ? _buildPreviewContent()
            : _buildPickerHint(),
      ),
    );
  }

  Widget _buildPreviewContent() {
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: _showDithered && _previewBytes != null
              // Preview dithered: tampilkan hasil nyata B&W dithering
              ? Image.memory(
                  _previewBytes!,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                )
              // Preview original dengan grayscale filter
              : ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0,      0,      0,      1, 0,
                  ]),
                  child: Image.file(_imageFile!, fit: BoxFit.contain),
                ),
        ),

        // Loading overlay saat generate preview
        if (_isGeneratingPreview)
          Container(
            decoration: BoxDecoration(
              color: Colors.black38,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 8),
                  Text('Memproses preview...',
                      style:
                          TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
          ),

        // Tombol ganti gambar
        Positioned(
          bottom: 8,
          right: 8,
          child: FloatingActionButton.small(
            onPressed: _pickImage,
            tooltip: 'Ganti Gambar',
            child: const Icon(Icons.edit),
          ),
        ),

        // Label mode preview (kiri bawah)
        if (_previewBytes != null)
          Positioned(
            bottom: 8,
            left: 8,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _showDithered ? 'Preview Cetak' : 'Gambar Asli',
                style:
                    const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPickerHint() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_photo_alternate_outlined,
            size: 64, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        Text('Tap untuk pilih gambar',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
        const SizedBox(height: 4),
        Text('Dari galeri atau kamera',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 13)),
      ],
    );
  }

  Widget _buildAlgorithmSelector() {
    final info = _algorithmInfo[_selectedAlgorithm]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Apply Image Effect',
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (_previewBytes != null)
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showDithered = !_showDithered),
                icon: Icon(
                    _showDithered ? Icons.visibility_off : Icons.visibility,
                    size: 16),
                label: Text(
                  _showDithered ? 'Lihat Asli' : 'Lihat Preview Cetak',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        // Selected algorithm card with tap to change
        _AlgorithmCard(
          icon: info.icon,
          label: info.label,
          description: info.description,
          onTap: _showAlgorithmPicker,
        ),
      ],
    );
  }

  void _showAlgorithmPicker() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Text(
                      'APPLY IMAGE EFFECT',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ...DitheringAlgorithm.values.map((alg) {
              final info = _algorithmInfo[alg]!;
              final isSelected = alg == _selectedAlgorithm;
              return ListTile(
                leading: Icon(
                  info.icon,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.grey,
                ),
                title: Text(info.label),
                trailing: isSelected
                    ? Icon(Icons.check,
                        color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  if (alg != _selectedAlgorithm) {
                    setState(() {
                      _selectedAlgorithm = alg;
                      _previewBytes = null;
                    });
                    _triggerPreview();
                  }
                },
              );
            }),
            const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrintButton() {
    return Consumer<PrinterProvider>(
      builder: (_, provider, __) {
        final connProvider = context.watch<ConnectionProvider>();
        final canPrint = connProvider.isConnected &&
            !provider.isPrinting &&
            !_isLoading &&
            !_isGeneratingPreview;

        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: canPrint ? _print : null,
            icon: (provider.isPrinting || _isGeneratingPreview)
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.print),
            label: Text(
              provider.isPrinting
                  ? 'Mencetak...'
                  : _isGeneratingPreview
                      ? 'Memproses...'
                      : !connProvider.isConnected
                          ? 'Hubungkan Printer Dulu'
                          : 'Cetak Gambar',
            ),
          ),
        );
      },
    );
  }

  Widget _buildTips() {
    return Card(
      color: Colors.blue.shade50,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline,
                    color: Colors.blue.shade700, size: 18),
                const SizedBox(width: 8),
                Text('Tips Cetak Gambar',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700)),
              ],
            ),
            const SizedBox(height: 8),
            const Text('• Pilih algoritma sesuai jenis gambar'),
            const Text('• Floyd Steinberg: terbaik untuk foto & SS'),
            const Text(
                '• Preview Cetak menampilkan hasil dithering sesungguhnya'),
            const Text('• Resolusi sumber otomatis disesuaikan ke printer'),
          ],
        ),
      ),
    );
  }
}

// ── Helper Widgets ────────────────────────────────────────────────────────────

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.borderColor,
    required this.child,
  });

  final Color color;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

class _AlgorithmInfo {
  final String label;
  final String description;
  final IconData icon;

  const _AlgorithmInfo({
    required this.label,
    required this.description,
    required this.icon,
  });
}

class _AlgorithmCard extends StatelessWidget {
  const _AlgorithmCard({
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }
}
