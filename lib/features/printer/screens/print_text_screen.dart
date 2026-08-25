import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../providers/printer_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../widgets/print_status_overlay.dart';

class PrintTextScreen extends StatefulWidget {
  const PrintTextScreen({super.key});

  @override
  State<PrintTextScreen> createState() => _PrintTextScreenState();
}

class _PrintTextScreenState extends State<PrintTextScreen> {
  final _textCtrl = TextEditingController();
  PosAlign _align = PosAlign.left;
  PosTextSize _fontSize = PosTextSize.size1;
  bool _bold = false;
  bool _underline = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak Teks')),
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
        // Input teks
        TextField(
          controller: _textCtrl,
          decoration: InputDecoration(
            labelText: 'Teks untuk dicetak',
            hintText: 'Ketik teks di sini...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            alignLabelWithHint: true,
          ),
          maxLines: 8,
          textAlignVertical: TextAlignVertical.top,
        ),
        const SizedBox(height: 20),

        // Alignment
        _sectionTitle('Alignment'),
        SegmentedButton<PosAlign>(
          segments: const [
            ButtonSegment(
                value: PosAlign.left,
                icon: Icon(Icons.format_align_left),
                label: Text('Kiri')),
            ButtonSegment(
                value: PosAlign.center,
                icon: Icon(Icons.format_align_center),
                label: Text('Tengah')),
            ButtonSegment(
                value: PosAlign.right,
                icon: Icon(Icons.format_align_right),
                label: Text('Kanan')),
          ],
          selected: {_align},
          onSelectionChanged: (v) => setState(() => _align = v.first),
        ),
        const SizedBox(height: 16),

        // Font size
        _sectionTitle('Ukuran Font'),
        SegmentedButton<PosTextSize>(
          segments: const [
            ButtonSegment(value: PosTextSize.size1, label: Text('Normal')),
            ButtonSegment(value: PosTextSize.size2, label: Text('Besar')),
          ],
          selected: {_fontSize},
          onSelectionChanged: (v) => setState(() => _fontSize = v.first),
        ),
        const SizedBox(height: 16),

        // Style toggles
        _sectionTitle('Gaya'),
        Row(
          children: [
            FilterChip(
              label: const Text('Bold'),
              selected: _bold,
              onSelected: (v) => setState(() => _bold = v),
              avatar: const Icon(Icons.format_bold, size: 18),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('Underline'),
              selected: _underline,
              onSelected: (v) => setState(() => _underline = v),
              avatar: const Icon(Icons.format_underline, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 24),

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
            label: Text(provider.isPrinting ? 'Mencetak...' : 'Cetak Teks'),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Preview'),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _textCtrl.text.isEmpty ? '(teks kosong)' : _textCtrl.text,
            textAlign: _align == PosAlign.center
                ? TextAlign.center
                : _align == PosAlign.right
                    ? TextAlign.right
                    : TextAlign.left,
            style: TextStyle(
              fontFamily: 'Courier',
              fontSize: _fontSize == PosTextSize.size2 ? 18 : 14,
              fontWeight: _bold ? FontWeight.bold : FontWeight.normal,
              decoration: _underline ? TextDecoration.underline : null,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _print() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teks tidak boleh kosong')),
      );
      return;
    }

    await context.read<PrinterProvider>().printText(
          text: text,
          align: _align,
          fontSize: _fontSize,
          bold: _bold,
          underline: _underline,
        );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
      );
}
