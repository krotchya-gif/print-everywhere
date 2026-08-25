import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import '../providers/printer_provider.dart';
import '../utils/image_processor.dart';
import '../widgets/dithering_picker.dart';
import '../widgets/print_status_overlay.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/widgets/connection_banner.dart';
import '../../../core/constants/app_constants.dart';

/// Lebar maksimum source yang disimpan di memori.
/// 2× lebar cetak 80mm sudah lebih dari cukup untuk kualitas dithering;
/// full-res 12MP tidak memberi manfaat & boros RAM.
const int _maxSourceWidthPx = AppConstants.paperWidth80Px * 2; // 1152

class PrintImageScreen extends StatefulWidget {
  const PrintImageScreen({
    super.key,
    this.initialImagePath,
    this.initialImagePaths,
  });

  /// Path gambar dari share intent (opsional) — satu file.
  final String? initialImagePath;

  /// Batch gambar dari share intent multi-file (opsional).
  final List<String>? initialImagePaths;

  @override
  State<PrintImageScreen> createState() => _PrintImageScreenState();
}

class _PrintImageScreenState extends State<PrintImageScreen> {
  final List<String> _paths = [];
  int _index = 0;

  img.Image? _sourceImage; // downscaled ≤2× lebar cetak (hemat memory)
  Uint8List? _previewBytes; // PNG dithered untuk preview
  bool _isLoading = false;
  bool _isGeneratingPreview = false;
  DitheringAlgorithm _selectedAlgorithm = DitheringAlgorithm.floydSteinberg;
  bool _showDithered = true; // toggle original ↔ dithered preview

  String? get _currentPath =>
      _paths.isEmpty ? null : _paths[_index.clamp(0, _paths.length - 1)];

  @override
  void initState() {
    super.initState();
    if (widget.initialImagePaths != null &&
        widget.initialImagePaths!.isNotEmpty) {
      _paths.addAll(widget.initialImagePaths!);
    } else if (widget.initialImagePath != null) {
      _paths.add(widget.initialImagePath!);
    }
    if (_paths.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadCurrentPath());
    }
  }

  // ── Image Loading ────────────────────────────────────────────────────────────

  Future<void> _loadCurrentPath() async {
    final path = _currentPath;
    if (path == null) return;
    await _loadImageFromPath(path);
  }

  Future<void> _loadImageFromPath(String path) async {
    final file = File(path);
    if (!await file.exists()) return;

    setState(() {
      _isLoading = true;
      _previewBytes = null;
    });

    try {
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        // Downscale besar → hemat RAM tanpa mengurangi kualitas cetak.
        _sourceImage = decoded.width > _maxSourceWidthPx
            ? img.copyResize(
                decoded,
                width: _maxSourceWidthPx,
                interpolation: img.Interpolation.cubic,
              )
            : decoded;
        _triggerPreview();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat gambar: $e')),
        );
      }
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
    final printWidthPx = paperWidth == PrinterWidth.mm58
        ? AppConstants.paperWidth58Px
        : AppConstants.paperWidth80Px;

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
    if (source == null || !mounted) return;

    final picker = ImagePicker();
    // Tidak membatasi maxWidth/maxHeight agar resolusi penuh (≥2× lebar cetak);
    // downscale ke _maxSourceWidthPx dilakukan setelah decode.
    final picked = await picker.pickImage(source: source, imageQuality: 95);
    if (picked == null) return;

    setState(() {
      _paths
        ..clear()
        ..add(picked.path);
      _index = 0;
    });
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

    final ok = await context
        .read<PrinterProvider>()
        .printImage(_sourceImage!, algorithm: _selectedAlgorithm);

    if (!ok || !mounted) return;

    // Batch mode: lanjut ke gambar berikutnya otomatis.
    if (_index < _paths.length - 1) {
      setState(() {
        _index++;
        _sourceImage = null;
        _previewBytes = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ $_index/${_paths.length} tercetak, memuat next...'),
        ),
      );
      await _loadCurrentPath();
    } else if (_paths.length > 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Semua ${_paths.length} gambar tercetak'),
          backgroundColor: Colors.green,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_paths.length > 1
            ? 'Cetak Gambar (${_index + 1}/${_paths.length})'
            : 'Cetak Gambar'),
      ),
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
        const ConnectionBanner(),
        const SizedBox(height: 12),
        _buildPreviewArea(),
        if (_currentPath != null) ...[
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

  Widget _buildPreviewArea() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 280,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
            width: 2,
          ),
        ),
        child:
            _currentPath != null ? _buildPreviewContent() : _buildPickerHint(),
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
                    0.2126, 0.7152, 0.0722, 0, 0, //
                    0.2126, 0.7152, 0.0722, 0, 0, //
                    0.2126, 0.7152, 0.0722, 0, 0, //
                    0, 0, 0, 1, 0,
                  ]),
                  child: Image.file(File(_currentPath!), fit: BoxFit.contain),
                ),
        ),

        // Loading overlay saat generate preview
        if (_isGeneratingPreview || _isLoading)
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Colors.white),
                  const SizedBox(height: 8),
                  Text(
                    _isLoading ? 'Memuat...' : 'Memproses preview...',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color:
                    Theme.of(context).colorScheme.scrim.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _showDithered ? 'Preview Cetak' : 'Gambar Asli',
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPickerHint() {
    final onSurface = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_photo_alternate_outlined,
            size: 64, color: onSurface.withValues(alpha: 0.5)),
        const SizedBox(height: 12),
        Text('Tap untuk pilih gambar',
            style: TextStyle(color: onSurface, fontSize: 16)),
        const SizedBox(height: 4),
        Text('Dari galeri atau kamera',
            style: TextStyle(
                color: onSurface.withValues(alpha: 0.6), fontSize: 13)),
      ],
    );
  }

  Widget _buildAlgorithmSelector() {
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
                onPressed: () => setState(() => _showDithered = !_showDithered),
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
        AlgorithmCard(
          algorithm: _selectedAlgorithm,
          onTap: _showAlgorithmPicker,
        ),
      ],
    );
  }

  Future<void> _showAlgorithmPicker() async {
    final selected = await showDitheringAlgorithmPicker(
      context: context,
      current: _selectedAlgorithm,
    );
    if (selected == null || selected == _selectedAlgorithm) return;
    setState(() {
      _selectedAlgorithm = selected;
      _previewBytes = null;
    });
    _triggerPreview();
  }

  Widget _buildPrintButton() {
    return Consumer<PrinterProvider>(
      builder: (_, provider, __) {
        final connProvider = context.watch<ConnectionProvider>();
        final canPrint = connProvider.isConnected &&
            !provider.isPrinting &&
            !_isLoading &&
            !_isGeneratingPreview &&
            _sourceImage != null;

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
                  : _isGeneratingPreview || _isLoading
                      ? 'Memproses...'
                      : !connProvider.isConnected
                          ? 'Hubungkan Printer Dulu'
                          : _paths.length > 1
                              ? 'Cetak Gambar (${_index + 1}/${_paths.length})'
                              : 'Cetak Gambar',
            ),
          ),
        );
      },
    );
  }

  Widget _buildTips() {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: scheme.primary, size: 18),
                const SizedBox(width: 8),
                Text('Tips Cetak Gambar',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: scheme.primary)),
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
