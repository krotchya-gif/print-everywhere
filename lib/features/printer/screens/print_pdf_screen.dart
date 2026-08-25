import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:image/image.dart' as img;
import '../providers/printer_provider.dart';
import '../utils/image_processor.dart';
import '../widgets/dithering_picker.dart';
import '../widgets/print_status_overlay.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/permission_helper.dart';
import '../../../core/utils/dialogs.dart' show showRationaleDialog;
import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../connection/widgets/connection_banner.dart';

class PrintPdfScreen extends StatefulWidget {
  const PrintPdfScreen({super.key, this.initialPath});

  /// Path PDF dari share intent / deep link (opsional).
  final String? initialPath;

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
  Uint8List?
      _firstPageOriginalBytes; // cache encodePng (JANGAN encode di build())
  Uint8List? _previewBytes;
  bool _isGeneratingPreview = false;
  DitheringAlgorithm _selectedAlgorithm = DitheringAlgorithm.floydSteinberg;
  bool _showDithered = true;
  int _currentPreviewPage = 1;

  @override
  void initState() {
    super.initState();
    final path = widget.initialPath;
    if (path != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_openPdfAt(path, name: path.split('/').last));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak PDF')),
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
        child:
            _pdfFile != null ? _buildFileSelectedView() : _buildFileEmptyView(),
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
            color: Theme.of(context)
                .colorScheme
                .onSurfaceVariant
                .withValues(alpha: 0.6),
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
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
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
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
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

    if (_previewBytes == null ||
        _firstPageImage == null ||
        _firstPageOriginalBytes == null) {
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
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]),
                  child: Image.memory(
                    _firstPageOriginalBytes!,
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
      title: 'PILIH KUALITAS CETAK',
    );
    if (selected == null || selected == _selectedAlgorithm) return;
    setState(() {
      _selectedAlgorithm = selected;
      _previewBytes = null;
    });
    _generatePreview();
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
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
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

  Future<void> _pickFile() async {
    // Android < 13 butuh READ_EXTERNAL_STORAGE; Android 13+ pakai system picker (tidak perlu permission)
    final needsPermission = !(await PermissionHelper.requestFilePermissions());
    if (!mounted) return;

    if (needsPermission) {
      // Tampilkan rationale dulu
      final shouldRequest = await showRationaleDialog(
        context,
        icon: Icons.folder_open,
        title: 'Izin Akses File',
        message:
            'Aplikasi membutuhkan akses penyimpanan untuk membuka file PDF yang akan dicetak.',
      );
      if (!shouldRequest || !mounted) return;

      final granted = await PermissionHelper.requestFilePermissions();
      if (!granted) {
        if (!mounted) return;
        _showPermissionDialog(
          title: 'Izin Penyimpanan Diperlukan',
          message:
              'Akses penyimpanan ditolak. Buka Pengaturan untuk mengizinkan.',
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

    await _openPdfAt(
      result.files.single.path!,
      name: result.files.single.name,
    );
  }

  /// Buka PDF dari path (dipakai picker & share intent).
  Future<void> _openPdfAt(String path, {String? name}) async {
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
        _pdfName = name ?? path.split('/').last;
        _pageCount = count;
        _currentPreviewPage = 1;
      });

      // Generate preview dengan dithering
      unawaited(_generatePreview());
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
    // Cache PNG original sekali per halaman preview (dipakai toggle
    // "Lihat Asli") — jangan encode berulang di dalam build().
    _firstPageOriginalBytes =
        Uint8List.fromList(img.encodePng(_firstPageImage!));
  }

  Future<void> _refreshPreview() async {
    if (_pdfFile == null) return;

    // Cycle ke halaman berikutnya
    final nextPage =
        _currentPreviewPage >= _pageCount ? 1 : _currentPreviewPage + 1;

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
    final paperWidth =
        connProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final printWidthPx = paperWidth == PrinterWidth.mm80
        ? AppConstants.paperWidth80Px
        : AppConstants.paperWidth58Px;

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
    final paperWidth =
        connProvider.activePrinter?.paperWidth ?? PrinterWidth.mm58;
    final printWidthPx = paperWidth == PrinterWidth.mm80
        ? AppConstants.paperWidth80Px
        : AppConstants.paperWidth58Px;

    // Buka dokumen SEKALI untuk semua halaman (jangan openFile per halaman).
    final doc = await PdfDocument.openFile(path);
    if (!mounted) {
      await doc.dispose();
      return;
    }
    try {
      await context.read<PrinterProvider>().printPdf(
            totalPages: _pageCount,
            algorithm: _selectedAlgorithm, // Pass algoritma yang dipilih
            renderPage: (pageNumber) async {
              final page = doc.pages[pageNumber - 1];

              // Skala adaptif berdasarkan lebar printer target:
              // render ~2x lebar cetak untuk kualitas dithering, jaga aspect ratio.
              final scale = ((printWidthPx * 2) / page.width).clamp(1.0, 4.0);
              final pageImage = await page.render(
                width: (page.width * scale).toInt(),
                height: (page.height * scale).toInt(),
              );

              if (pageImage == null) return null;

              return img.Image.fromBytes(
                width: pageImage.width,
                height: pageImage.height,
                bytes: pageImage.pixels.buffer,
                order: img.ChannelOrder.rgba,
              );
            },
          );
    } finally {
      await doc.dispose();
    }
  }
}
