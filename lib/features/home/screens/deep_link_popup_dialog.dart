import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../connection/models/printer_device.dart';
import '../../connection/providers/connection_provider.dart';
import '../../printer/providers/printer_provider.dart';

/// Dialog popup style untuk handle print dari Deep Link (KasirToko)
/// Mirip seperti RawBT - small dialog dengan pilihan printer,
/// preview struk, dan progress pengiriman per-chunk yang nyata.
///
/// ESC/POS building ada di [PrinterProvider.printRawText] (service layer) —
/// widget ini hanya UI.
class DeepLinkPopupDialog extends StatefulWidget {
  final String strukText;
  final String? charset;

  const DeepLinkPopupDialog({
    super.key,
    required this.strukText,
    this.charset,
  });

  @override
  State<DeepLinkPopupDialog> createState() => _DeepLinkPopupDialogState();
}

class _DeepLinkPopupDialogState extends State<DeepLinkPopupDialog> {
  bool _isPrinting = false;
  String _statusMessage = 'Struk diterima';
  int _sentBytes = 0;
  int _totalBytes = 0;
  bool _showPreview = false;

  @override
  void initState() {
    super.initState();
    _totalBytes = widget.strukText.length;
  }

  Future<void> _doPrint(PrinterDevice printer) async {
    setState(() {
      _isPrinting = true;
      _showPreview = false;
      _statusMessage = 'Mengirim ke printer...';
      _sentBytes = 0;
    });

    try {
      final printerProvider = context.read<PrinterProvider>();

      final ok = await printerProvider.printRawText(
        text: widget.strukText,
        charset: widget.charset ?? 'utf-8',
        onProgress: (sent, total) {
          if (!mounted) return;
          setState(() {
            _sentBytes = sent;
            _totalBytes = total;
            _statusMessage =
                'Mengirim $sent/$total byte (${(sent * 100 ~/ (total == 0 ? 1 : total))}%)';
          });
        },
      );

      if (mounted) {
        setState(() {
          _statusMessage = ok
              ? '✅ Berhasil dicetak'
              : '❌ Gagal: ${printerProvider.errorMessage}';
          _isPrinting = ok;
        });

        if (ok) {
          // Tutup dialog setelah 1 detik
          await Future.delayed(const Duration(seconds: 1));
          if (mounted) Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isPrinting = false;
          _statusMessage = '❌ Gagal: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connProvider = context.watch<ConnectionProvider>();
    final savedPrinters = connProvider.savedPrinters;
    final activePrinter = connProvider.activePrinter;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 320,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon Printer
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.print,
                size: 28,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),

            // Title
            Text(
              'Print Everywhere',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 20),

            // Printer Selection Dropdown
            if (savedPrinters.isEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber,
                      color: Theme.of(context).colorScheme.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Belum ada printer tersimpan',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              _buildPrinterDropdown(savedPrinters, activePrinter),

            const SizedBox(height: 16),

            // Preview struk (toggle)
            if (_showPreview) ...[
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    widget.strukText,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Status
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Text(
                    _statusMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_isPrinting && _totalBytes > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _sentBytes / _totalBytes,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$_sentBytes / $_totalBytes bytes',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed:
                        _isPrinting ? null : () => Navigator.of(context).pop(),
                    child: const Text('CANCEL'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPrinting
                        ? null
                        : () => setState(() => _showPreview = !_showPreview),
                    icon: Icon(
                      _showPreview ? Icons.visibility_off : Icons.visibility,
                      size: 16,
                    ),
                    label: const Text('PREVIEW'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: (_isPrinting || savedPrinters.isEmpty)
                        ? null
                        : () => _doPrint(activePrinter ?? savedPrinters.first),
                    child: _isPrinting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('PRINT'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrinterDropdown(
      List<PrinterDevice> printers, PrinterDevice? active) {
    PrinterDevice? selectedPrinter = active;
    if (selectedPrinter == null && printers.isNotEmpty) {
      selectedPrinter = printers.first;
    }

    return DropdownButtonFormField<PrinterDevice>(
      initialValue: selectedPrinter,
      isExpanded: true,
      decoration: InputDecoration(
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      items: printers.map((printer) {
        return DropdownMenuItem<PrinterDevice>(
          value: printer,
          child: Text(
            printer.name,
            style: const TextStyle(fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
        );
      }).toList(),
      onChanged: _isPrinting
          ? null
          : (printer) {
              if (printer != null) {
                context.read<ConnectionProvider>().tryAutoReconnect();
              }
            },
    );
  }
}
