import 'package:flutter/material.dart';

import '../../../services/print_history_service.dart';

/// Layar riwayat cetak: daftar job terakhir (maks
/// [historyMaxEntries] entri) dengan status sukses/gagal.
class PrintHistoryScreen extends StatefulWidget {
  const PrintHistoryScreen({super.key});

  @override
  State<PrintHistoryScreen> createState() => _PrintHistoryScreenState();
}

class _PrintHistoryScreenState extends State<PrintHistoryScreen> {
  @override
  void initState() {
    super.initState();
    PrintHistoryService.instance.addListener(_onChange);
    PrintHistoryService.instance.ensureLoaded();
  }

  @override
  void dispose() {
    PrintHistoryService.instance.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  String _formatTime(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Baru saja';
    if (d.inHours < 1) return '${d.inMinutes} menit lalu';
    if (d.inDays < 1) return '${d.inHours} jam lalu';
    return '${t.day}/${t.month}/${t.year} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final entries = PrintHistoryService.instance.entries;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Cetak'),
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Hapus riwayat',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Hapus semua riwayat?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('BATAL'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('HAPUS'),
                      ),
                    ],
                  ),
                );
                if (ok == true) await PrintHistoryService.instance.clear();
              },
            ),
        ],
      ),
      body: entries.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long,
                      size: 64,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text('Belum ada riwayat cetak',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          )),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(8),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (_, i) {
                final e = entries[i];
                final scheme = Theme.of(context).colorScheme;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: e.success
                        ? scheme.primaryContainer
                        : scheme.errorContainer,
                    child: Icon(
                      e.success ? Icons.check : Icons.close,
                      size: 18,
                      color: e.success
                          ? scheme.onPrimaryContainer
                          : scheme.onErrorContainer,
                    ),
                  ),
                  title: Text(
                    e.title.isEmpty ? '(${e.kind})' : e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${e.kind}${e.printerName.isEmpty ? '' : ' · ${e.printerName}'}'
                    ' · ${_formatTime(e.time)}'
                    '${e.bytesLength > 0 ? ' · ${e.bytesLength} B' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
    );
  }
}
