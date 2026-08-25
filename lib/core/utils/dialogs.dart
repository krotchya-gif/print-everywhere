import 'package:flutter/material.dart';

/// Dialog rationale permission yang konsisten di seluruh app.
/// Return `true` bila user setuju minta izin, `false` selain itu.
Future<bool> showRationaleDialog(
  BuildContext context, {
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
