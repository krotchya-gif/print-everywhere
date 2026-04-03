import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:image/image.dart' as img;
import '../providers/printer_provider.dart';
import '../utils/image_processor.dart';
import '../widgets/print_status_overlay.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/permission_helper.dart';
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/screens/connection_screen.dart';

class PrintPdfScreen extends StatefulWidget {
  const PrintPdfScreen({super.key});

  @override
  State<PrintPdfScreen> createState() => _PrintPdfScreenState();
}

class _PrintPdfScreenState extends State<PrintPdfScreen> {
  File? _pdfFile;
  String? _pdfName;
  int _pageCount = 0;
  bool _isLoading = false;
  
  // Preview & dithering
  img.Image? _firstPageImage;
  Uint8List? _previewBytes;
  bool _isGeneratingPreview = false;
  DitheringAlgorithm _selectedAlgorithm = DitheringAlgorithm.floydSteinberg;
  bool _showDithered = true;
  int _currentPreviewPage = 1;

  /// Map algoritma ke label dan deskripsi UI
  static const Map<DitheringAlgorithm, _AlgorithmInfo> _algorithmInfo = {
    DitheringAlgorithm.floydSteinberg: _AlgorithmInfo(
      label: 'Floyd Steinberg',
      description: 'Error diffusion klasik, terbaik untuk foto & dokumen',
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak PDF')),
      body: Stack(
        children: [
          _buildBody(),
          Consumer<PrinterProvider>(
            builder: (_, provider, __) => PrintStatusOverlay(provider: provider),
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
        _buildFilePicker(),
        const SizedBox(height: 20),
        if (_pdfFile != null) ...[
          _buildPageInfo(),
          const SizedBox(height: 16),
          _buildPreviewSection(),
          const SizedBox(height: 16),
          _buildAlgorithmSelector(),
          const SizedBox(height: 16),
          _buildProgressSection(),
          const SizedBox(height: 20),
          _buildPrintButton(),
        ] else
          _buildTips(),
        const SizedBox(height: 16),
      ],
    );
  }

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

  Widget _buildFilePicker() {
    return GestureDetector(
      onTap: _isLoading ? null : _pickFile,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
            width: 2,
          ),
        ),
        child: _pdfFile != null ? _buildFileSelectedView() : _buildFileEmptyView(),
      ),
    );
  }

  Widget _buildFileEmptyView() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.picture_as_pdf_outlined,
          size: 48,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
        const SizedBox(height: 12),
        Text(
          'Tap untuk pilih file PDF',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Format: .pdf',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  Widget _buildFileSelectedView() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(Icons.picture_as_pdf, size: 48, color: Colors.red.shade400),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _pdfName ?? 'File PDF',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$_pageCount halaman',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isLoading ? null : _pickFile,
            icon: const Icon(Icons.swap_horiz),
            tooltip: 'Ganti File',
          ),
        ],
      ),
    );
  }

  Widget _buildPageInfo() {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 18,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Akan mencetak $_pageCount halaman dengan lebar kertas '
                '${context.read<ConnectionProvider>().activePrinter?.paperWidth == PrinterWidth.mm80 ? '80mm' : '58mm'}',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Preview Halaman',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const Spacer(),
            if (_pageCount > 1)
              TextButton.icon(
                onPressed: _isGeneratingPreview ? null : _refreshPreview,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text('Hal $_currentPreviewPage/$_pageCount'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 320,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
              width: 2,
            ),
          ),
          child: _buildPreviewContent(),
        ),
        if (_previewBytes != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _showDithered = !_showDithered),
                icon: Icon(
                  _showDithered ? Icons.visibility_off : Icons.visibility,
                  size: 18,
                ),
                label: Text(
                  _showDithered ? 'Lihat Asli' : 'Lihat Hasil Cetak',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreviewContent() {
    if (_isGeneratingPreview) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              'Memproses preview...',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    if (_previewBytes == null || _firstPageImage == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.preview_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              'Preview akan muncul di sini',
              style: TextStyle(color: Colors.grey.shade500),
            ),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: _showDithered
              ? Image.memory(
                  _previewBytes!,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                )
              : ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0.2126, 0.7152, 0.0722, 0, 0,
                    0,      0,      0,      1, 0,
                  ]),
                  child: Image.memory(
                    Uint8List.fromList(img.encodePng(_firstPageImage!)),
                    fit: BoxFit.contain,
                  ),
                ),
        ),
        // Label mode preview
        Positioned(
          bottom: 8,
          left: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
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

  Widget _buildAlgorithmSelector() {
    final info = _algorithmInfo[_selectedAlgorithm]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kualitas Cetak',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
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
                      'PILIH KUALITAS CETAK',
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
                subtitle: Text(
                  info.description,
                  style: const TextStyle(fontSize: 12),
                ),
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
                    _generatePreview();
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

  Widget _buildProgressSection() {
    return Consumer<PrinterProvider>(
      builder: (_, provider, __) {
        if (!provider.isPdfPrinting) return const SizedBox.shrink();
        final progress = provider.pdfTotalPages > 0
            ? provider.pdfCurrentPage / provider.pdfTotalPages
            : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Halaman ${provider.pdfCurrentPage} / ${provider.pdfTotalPages}',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 4),
          ],
        );
      },
    );
  }

  Widget _buildPrintButton() {
    return Consumer<PrinterProvider>(
      builder: (_, provider, __) => FilledButton.icon(
        onPressed: (provider.isPrinting || _isLoading || _pdfFile == null)
            ? null
            : _print,
        icon: (provider.isPrinting || _isLoading)
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.print),
        label: Text(
          provider.isPdfPrinting
              ? 'Halaman ${provider.pdfCurrentPage}/${provider.pdfTotalPages}...'
              : provider.isPrinting
                  ? 'Mencetak...'
                  : 'Cetak PDF ($_pageCount halaman)',
        ),
      ),
    );
  }

  Widget _buildTips() {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'Tips Cetak PDF',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('• Preview menunjukkan hasil cetak sebenarnya'),
            const Text('• Pilih algoritma Floyd Steinberg untuk dokumen teks'),
            const Text('• Lebar otomatis: 58mm (384px) atau 80mm (576px)'),
            const Text('• PDF dengan teks besar lebih terbaca di thermal'),
          ],
        ),
      ),
    );
  }

  void _showPermissionDialog({
    required String title,
    required String message,
    required VoidCallback onOpenSettings,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              onOpenSettings();
            },
            child: const Text('Buka Pengaturan'),
          ),
        ],
      ),
    );
  }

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

  Future<void> _pickFile() async {
    // Android < 13 butuh READ_EXTERNAL_STORAGE; Android 13+ pakai system picker (tidak perlu permission)
    final needsPermission = !(await PermissionHelper.requestFilePermissions());
    if (!mounted) return;

    if (needsPermission) {
      // Tampilkan rationale dulu
      final shouldRequest = await _showRationaleDialog(
        icon: Icons.folder_open,
        title: 'Izin Akses File',
        message: 'Aplikasi membutuhkan akses penyimpanan untuk membuka file PDF yang akan dicetak.',
      );
      if (!shouldRequest || !mounted) return;

      final granted = await PermissionHelper.requestFilePermissions();
      if (!granted) {
        if (!mounted) return;
        _showPermissionDialog(
          title: 'Izin Penyimpanan Diperlukan',
          message: 'Akses penyimpanan ditolak. Buka Pengaturan untuk mengizinkan.',
          onOpenSettings: () => PermissionHelper.openPermissionSettings(),
        );
        return;
      }
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: false,
    );

    if (result == null || result.files.single.path == null) return;

    final path = result.files.single.path!;
    setState(() => _isLoading = true);

    try {
      final doc = await PdfDocument.openFile(path);
      final count = doc.pages.length;
      
      // Render halaman pertama untuk preview
      if (count > 0) {
        await _renderPageForPreview(doc, 1);
      }
      
      await doc.dispose();

      setState(() {
        _pdfFile = File(path);
        _pdfName = result.files.single.name;
        _pageCount = count;
        _currentPreviewPage = 1;
      });
      
      // Generate preview dengan dithering
      _generatePreview();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _renderPageForPreview(PdfDocument doc, int pageNumber) async {
    final page = doc.pages[pageNumber - 1];
    
    // Render PDF dengan resolusi tinggi untuk kualitas lebih baik
    // Gunakan scale factor agar konten tidak terlalu kecil
    const scaleFactor = 2.0; // Render 2x untuk kualitas
    final renderWidth = (page.width * scaleFactor).toInt();
    final renderHeight = (page.height * scaleFactor).toInt();
    
    final pageImage = await page.render(
      width: renderWidth,
      height: renderHeight,
    );
    
    if (pageImage == null) return;

    _firstPageImage = img.Image.fromBytes(
      width: pageImage.width,
      height: pageImage.height,
      bytes: pageImage.pixels.buffer,
      order: img.ChannelOrder.rgba,
    );
  }

  Future<void> _refreshPreview() async {
    if (_pdfFile == null) return;
    
    // Cycle ke halaman berikutnya
    final nextPage = _currentPreviewPage >= _pageCount ? 1 : _currentPreviewPage + 1;
    
    setState(() {
      _isGeneratingPreview = true;
      _currentPreviewPage = nextPage;
    });

    try {
      final doc = await PdfDocument.openFile(_pdfFile!.path);
      await _renderPageForPreview(doc, nextPage);
      await doc.dispose();
      
      await _generatePreview();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat preview: $e')),
        );
      }
    }
  }

  Future<void> _generatePreview() async {
    if (_firstPageImage == null) return;
    
    setState(() => _isGeneratingPreview = true);

    final connProvider = context.read<ConnectionProvider>();
    final paperWidth = connProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final printWidthPx = paperWidth == PrinterWidth.mm80 ? 576 : 384;

    try {
      final bytes = await ImageProcessor.generatePreview(
        source: _firstPageImage!,
        printWidthPx: printWidthPx,
        algorithm: _selectedAlgorithm,
      );
      
      if (mounted) {
        setState(() {
          _previewBytes = bytes;
          _isGeneratingPreview = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGeneratingPreview = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal generate preview: $e')),
        );
      }
    }
  }

  Future<void> _print() async {
    if (_pdfFile == null) return;

    final path = _pdfFile!.path;
    final connProvider = context.read<ConnectionProvider>();
    final paperWidth = connProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final printWidthPx = paperWidth == PrinterWidth.mm80 ? 576 : 384;

    await context.read<PrinterProvider>().printPdf(
      totalPages: _pageCount,
      algorithm: _selectedAlgorithm, // Pass algoritma yang dipilih
      renderPage: (pageNumber) async {
        final doc = await PdfDocument.openFile(path);
        try {
          final page = doc.pages[pageNumber - 1];
          
          // Render PDF dengan resolusi tinggi untuk kualitas optimal
          final scaleFactor = 2.0;
          final renderWidth = (page.width * scaleFactor).toInt();
          final renderHeight = (page.height * scaleFactor).toInt();
          
          final pageImage = await page.render(
            width: renderWidth,
            height: renderHeight,
          );
          
          if (pageImage == null) return null;

          return img.Image.fromBytes(
            width: pageImage.width,
            height: pageImage.height,
            bytes: pageImage.pixels.buffer,
            order: img.ChannelOrder.rgba,
          );
        } finally {
          await doc.dispose();
        }
      },
    );
  }
}

// ── Helper Classes ─────────────────────────────────────────────────────────────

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
