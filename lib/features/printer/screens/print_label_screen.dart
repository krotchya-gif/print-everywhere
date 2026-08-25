import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../providers/printer_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../widgets/print_status_overlay.dart';

enum LabelType { barcode, qrCode, combined }

class PrintLabelScreen extends StatefulWidget {
  const PrintLabelScreen({super.key});

  @override
  State<PrintLabelScreen> createState() => _PrintLabelScreenState();
}

class _PrintLabelScreenState extends State<PrintLabelScreen> {
  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _barcodeDataCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();

  LabelType _labelType = LabelType.barcode;
  BarcodeType _barcodeType = BarcodeType.code128;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _barcodeDataCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak Label & Barcode')),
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
        // Tipe label
        _sectionTitle('Jenis Label'),
        SegmentedButton<LabelType>(
          segments: const [
            ButtonSegment(
                value: LabelType.barcode,
                icon: Icon(Icons.barcode_reader),
                label: Text('Barcode')),
            ButtonSegment(
                value: LabelType.qrCode,
                icon: Icon(Icons.qr_code),
                label: Text('QR Code')),
            ButtonSegment(
                value: LabelType.combined,
                icon: Icon(Icons.label),
                label: Text('Label')),
          ],
          selected: {_labelType},
          onSelectionChanged: (v) => setState(() => _labelType = v.first),
        ),
        const SizedBox(height: 16),

        // Tipe barcode (hanya muncul bila barcode)
        if (_labelType == LabelType.barcode) ...[
          _sectionTitle('Format Barcode'),
          SegmentedButton<BarcodeType>(
            segments: const [
              ButtonSegment(value: BarcodeType.code128, label: Text('Code128')),
              ButtonSegment(value: BarcodeType.ean13, label: Text('EAN13')),
              ButtonSegment(value: BarcodeType.code39, label: Text('Code39')),
            ],
            selected: {_barcodeType},
            onSelectionChanged: (v) => setState(() => _barcodeType = v.first),
          ),
          const SizedBox(height: 16),
        ],

        // Field input
        _sectionTitle('Data'),
        TextField(
          controller: _titleCtrl,
          decoration: _decoration('Judul Label *', Icons.label),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _subtitleCtrl,
          decoration: _decoration('Sub-judul (opsional)', Icons.notes),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _barcodeDataCtrl,
          decoration: _decoration(
            _labelType == LabelType.qrCode
                ? 'Data QR Code *'
                : 'Data Barcode *',
            Icons.data_object,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _priceCtrl,
          decoration: _decoration('Harga (opsional, Rp)', Icons.attach_money),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 20),

        // Preview
        _buildPreview(),
        const SizedBox(height: 24),

        // Print button
        Consumer<PrinterProvider>(
          builder: (_, provider, __) => FilledButton.icon(
            onPressed: provider.isPrinting ? null : _print,
            icon: provider.isPrinting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.print),
            label: Text(provider.isPrinting ? 'Mencetak...' : 'Cetak Label'),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildPreview() {
    final data = _barcodeDataCtrl.text.trim();
    final title = _titleCtrl.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Preview'),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              if (title.isNotEmpty)
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              if (_subtitleCtrl.text.isNotEmpty)
                Text(
                  _subtitleCtrl.text,
                  style: TextStyle(color: Colors.grey.shade600),
                  textAlign: TextAlign.center,
                ),
              if (_priceCtrl.text.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Rp ${_priceCtrl.text.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.')}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ],
              if (data.isNotEmpty) ...[
                const SizedBox(height: 12),
                if (_labelType == LabelType.qrCode)
                  QrImageView(
                    data: data,
                    version: QrVersions.auto,
                    size: 120,
                  )
                else
                  Column(
                    children: [
                      Container(
                        height: 60,
                        color: Colors.grey.shade200,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Center(
                          child: Text(
                            '||| ${data.substring(0, data.length.clamp(0, 20))} |||',
                            style: const TextStyle(
                              fontFamily: 'Courier',
                              fontSize: 20,
                              letterSpacing: 2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(data,
                          style: const TextStyle(
                              fontSize: 11, fontFamily: 'Courier')),
                    ],
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Isi data barcode/QR',
                    style: TextStyle(color: Colors.grey.shade400),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _print() async {
    final title = _titleCtrl.text.trim();
    final data = _barcodeDataCtrl.text.trim();

    if (title.isEmpty) {
      _showSnack('Judul label tidak boleh kosong');
      return;
    }
    if (data.isEmpty) {
      _showSnack('Data barcode/QR tidak boleh kosong');
      return;
    }

    final provider = context.read<PrinterProvider>();
    final price = double.tryParse(_priceCtrl.text);

    if (_labelType == LabelType.qrCode) {
      await provider.printQrCode(data: data, label: title);
    } else if (_labelType == LabelType.barcode) {
      await provider.printBarcode(data: data, type: _barcodeType, label: title);
    } else {
      // Combined label
      await provider.printLabel(
        title: title,
        subtitle: _subtitleCtrl.text.trim().isEmpty
            ? null
            : _subtitleCtrl.text.trim(),
        barcodeData: data,
        barcodeType: _barcodeType,
        price: price,
      );
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
      );

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
      );
}
