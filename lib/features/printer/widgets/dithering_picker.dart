import 'package:flutter/material.dart';

import '../utils/image_processor.dart';

/// Info UI untuk satu algoritma dithering.
class AlgorithmInfo {
  final String label;
  final String description;
  final IconData icon;

  const AlgorithmInfo({
    required this.label,
    required this.description,
    required this.icon,
  });
}

/// Satu-sumber-data label/deskripsi algoritma (dipakai screen Gambar & PDF).
const Map<DitheringAlgorithm, AlgorithmInfo> kDitheringAlgorithmInfo = {
  DitheringAlgorithm.floydSteinberg: AlgorithmInfo(
    label: 'Floyd Steinberg',
    description: 'Error diffusion klasik, terbaik untuk foto & screenshot',
    icon: Icons.photo,
  ),
  DitheringAlgorithm.blackAndWhite: AlgorithmInfo(
    label: 'Black & White',
    description: 'Simple threshold, tanpa dithering',
    icon: Icons.contrast,
  ),
  DitheringAlgorithm.bayerMatrix: AlgorithmInfo(
    label: 'Bayer Matrix',
    description: 'Ordered dithering dengan pola dot',
    icon: Icons.grid_on,
  ),
  DitheringAlgorithm.sketch: AlgorithmInfo(
    label: 'Sketch',
    description: 'Edge detection untuk efek gambar tangan',
    icon: Icons.brush,
  ),
  DitheringAlgorithm.atkinson: AlgorithmInfo(
    label: 'Atkinson',
    description: 'Error diffusion Apple Mac, garis tajam',
    icon: Icons.branding_watermark,
  ),
  DitheringAlgorithm.burkes: AlgorithmInfo(
    label: 'Burkes',
    description: 'Variasi Floyd-Steinberg dengan radius lebar',
    icon: Icons.texture,
  ),
  DitheringAlgorithm.sierra: AlgorithmInfo(
    label: 'Sierra',
    description: 'Error diffusion dengan radius lebih lebar',
    icon: Icons.blur_on,
  ),
  DitheringAlgorithm.jarvisJudiceNinke: AlgorithmInfo(
    label: 'Jarvis-Judice-Ninke',
    description: 'Terbaik untuk teks struk, lebih tajam dari Floyd-Steinberg',
    icon: Icons.auto_fix_high,
  ),
  DitheringAlgorithm.stucki: AlgorithmInfo(
    label: 'Stucki',
    description: 'Alternatif JJN, grain lebih halus untuk logo',
    icon: Icons.grain,
  ),
};

/// Card algoritma terpilih — tap untuk membuka picker.
class AlgorithmCard extends StatelessWidget {
  final DitheringAlgorithm algorithm;
  final VoidCallback onTap;

  const AlgorithmCard({
    super.key,
    required this.algorithm,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final info = kDitheringAlgorithmInfo[algorithm]!;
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
            Icon(info.icon, color: color, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    info.label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.description,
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

/// Bottom sheet pemilih algoritma.
/// Return algoritma baru, atau null bila ditutup / tidak berubah.
Future<DitheringAlgorithm?> showDitheringAlgorithmPicker({
  required BuildContext context,
  required DitheringAlgorithm current,
  String title = 'APPLY IMAGE EFFECT',
}) {
  return showModalBottomSheet<DitheringAlgorithm>(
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
                    title,
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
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
              final info = kDitheringAlgorithmInfo[alg]!;
              final isSelected = alg == current;
              final primary = Theme.of(ctx).colorScheme.primary;
              return ListTile(
                leading: Icon(
                  info.icon,
                  color: isSelected ? primary : Colors.grey,
                ),
                title: Text(info.label),
                subtitle: Text(
                  info.description,
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: isSelected ? Icon(Icons.check, color: primary) : null,
                onTap: () => Navigator.pop(ctx, alg),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
