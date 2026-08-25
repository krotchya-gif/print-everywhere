import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../connection/providers/connection_provider.dart';
import '../../connection/screens/connection_screen.dart';

/// Banner status koneksi untuk layar cetak:
/// - Reconnecting → oranye dengan spinner
/// - Tidak terhubung → amber dengan tombol "Hubungkan"
/// - Terhubung → tidak tampil
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ConnectionProvider>(
      builder: (_, provider, __) {
        if (provider.isConnected) return const SizedBox.shrink();

        if (provider.isReconnecting) {
          return _banner(
            context,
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

        return _banner(
          context,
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
                  MaterialPageRoute(builder: (_) => const ConnectionScreen()),
                ),
                child: const Text('Hubungkan'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _banner(
    BuildContext context, {
    required Color color,
    required Color borderColor,
    required Widget child,
  }) {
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
