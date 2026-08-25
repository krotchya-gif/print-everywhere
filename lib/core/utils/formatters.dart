/// Formatter angka/mata uang bersama.
library;

/// Format Rupiah tanpa desimal: 15000 → "Rp 15.000"
String formatCurrency(num amount) {
  final formatted = amount.toStringAsFixed(0).replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (match) => '.',
      );
  return 'Rp $formatted';
}
