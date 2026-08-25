import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/printer_provider.dart';
import '../builders/receipt_builder.dart';
import '../../../core/constants/app_constants.dart';
import '../widgets/print_status_overlay.dart';

class PrintReceiptScreen extends StatefulWidget {
  const PrintReceiptScreen({super.key});

  @override
  State<PrintReceiptScreen> createState() => _PrintReceiptScreenState();
}

class _PrintReceiptScreenState extends State<PrintReceiptScreen> {
  final _storeNameCtrl =
      TextEditingController(text: AppConstants.defaultStoreName);
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cashierCtrl = TextEditingController();
  final _footerCtrl = TextEditingController(text: AppConstants.defaultFooter);
  final _taxCtrl = TextEditingController(text: '0');
  final _discountCtrl = TextEditingController(text: '0');

  final List<_ItemRow> _items = [_ItemRow()];

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _cashierCtrl.dispose();
    _footerCtrl.dispose();
    _taxCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  double get _subtotal =>
      _items.fold(0, (sum, item) => sum + item.qty * item.price);
  double get _tax => double.tryParse(_taxCtrl.text.replaceAll('.', '')) ?? 0;
  double get _discount =>
      double.tryParse(_discountCtrl.text.replaceAll('.', '')) ?? 0;
  double get _total => _subtotal + _tax - _discount;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak Struk')),
      body: Stack(
        children: [
          _buildForm(),
          Consumer<PrinterProvider>(
            builder: (_, provider, __) =>
                PrintStatusOverlay(provider: provider),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return ListView(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      children: [
        _sectionTitle('Informasi Toko'),
        _textField(_storeNameCtrl, 'Nama Toko *', Icons.store),
        const SizedBox(height: 10),
        _textField(_addressCtrl, 'Alamat', Icons.location_on),
        const SizedBox(height: 10),
        _textField(_phoneCtrl, 'Nomor Telepon', Icons.phone,
            type: TextInputType.phone),
        const SizedBox(height: 10),
        _textField(_cashierCtrl, 'Nama Kasir', Icons.person),
        const SizedBox(height: 20),
        _sectionTitle('Item Belanja'),
        ..._items.asMap().entries.map((e) => _buildItemRow(e.key, e.value)),
        TextButton.icon(
          onPressed: _addItem,
          icon: const Icon(Icons.add),
          label: const Text('Tambah Item'),
        ),
        const SizedBox(height: 12),
        _sectionTitle('Pembayaran'),
        _textField(_discountCtrl, 'Diskon (Rp)', Icons.discount,
            type: TextInputType.number),
        const SizedBox(height: 10),
        _textField(_taxCtrl, 'Pajak (Rp)', Icons.receipt_long,
            type: TextInputType.number),
        const SizedBox(height: 12),
        _buildTotalCard(),
        const SizedBox(height: 12),
        _sectionTitle('Footer'),
        _textField(_footerCtrl, 'Pesan Footer', Icons.message, maxLines: 2),
        const SizedBox(height: 24),
        _buildPrintButton(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildItemRow(int index, _ItemRow item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Text('Item ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                if (_items.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _removeItem(index),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: item.nameCtrl,
              decoration: _inputDecoration('Nama Item *'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: item.qtyCtrl,
                    decoration: _inputDecoration('Qty'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: item.priceCtrl,
                    decoration: _inputDecoration('Harga (Rp)'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalCard() {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _totalRow('Subtotal', _subtotal),
            if (_discount > 0) _totalRow('Diskon', -_discount, isRed: true),
            if (_tax > 0) _totalRow('Pajak', _tax),
            const Divider(),
            _totalRow('TOTAL', _total, isBold: true, fontSize: 18),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, double amount,
      {bool isBold = false, bool isRed = false, double fontSize = 14}) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
      color: isRed ? Colors.red : null,
      fontSize: fontSize,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(_formatCurrency(amount), style: style),
        ],
      ),
    );
  }

  Widget _buildPrintButton() {
    return Consumer<PrinterProvider>(
      builder: (_, provider, __) {
        return FilledButton.icon(
          onPressed: provider.isPrinting ? null : _print,
          icon: provider.isPrinting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.print),
          label: Text(provider.isPrinting ? 'Mencetak...' : 'Cetak Struk'),
        );
      },
    );
  }

  void _addItem() => setState(() => _items.add(_ItemRow()));
  void _removeItem(int index) => setState(() {
        _items[index].dispose();
        _items.removeAt(index);
      });

  Future<void> _print() async {
    final storeName = _storeNameCtrl.text.trim();
    if (storeName.isEmpty) {
      _showError('Nama toko tidak boleh kosong');
      return;
    }

    final receiptItems = _items
        .where((i) => i.nameCtrl.text.isNotEmpty)
        .map((i) => ReceiptItem(
              name: i.nameCtrl.text,
              qty: int.tryParse(i.qtyCtrl.text) ?? 1,
              price: double.tryParse(i.priceCtrl.text) ?? 0,
            ))
        .toList();

    if (receiptItems.isEmpty) {
      _showError('Tambahkan minimal 1 item');
      return;
    }

    await context.read<PrinterProvider>().printReceipt(
          storeName: storeName,
          address: _addressCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          cashierName: _cashierCtrl.text.trim(),
          items: receiptItems,
          total: _total,
          tax: _tax,
          discount: _discount,
          footer: _footerCtrl.text.trim(),
        );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      );

  Widget _textField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType type = TextInputType.text,
    int maxLines = 1,
  }) =>
      TextField(
        controller: ctrl,
        decoration: _inputDecoration(label, icon: icon),
        keyboardType: type,
        maxLines: maxLines,
      );

  InputDecoration _inputDecoration(String label, {IconData? icon}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: icon != null ? Icon(icon) : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
      );

  String _formatCurrency(double amount) {
    final formatted = amount.abs().toStringAsFixed(0).replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => '.',
        );
    return amount < 0 ? '-Rp $formatted' : 'Rp $formatted';
  }
}

class _ItemRow {
  final nameCtrl = TextEditingController();
  final qtyCtrl = TextEditingController(text: '1');
  final priceCtrl = TextEditingController();

  double get price => double.tryParse(priceCtrl.text) ?? 0;
  int get qty => int.tryParse(qtyCtrl.text) ?? 1;

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }
}
