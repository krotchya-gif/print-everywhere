import 'package:flutter/material.dart';
import '../providers/printer_provider.dart';

class PrintStatusOverlay extends StatelessWidget {
  final PrinterProvider provider;

  const PrintStatusOverlay({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    if (provider.status == PrintStatus.idle ||
        provider.status == PrintStatus.printing) {
      return const SizedBox.shrink();
    }

    final isSuccess = provider.status == PrintStatus.success;
    final color = isSuccess ? Colors.green : Colors.red;
    final icon = isSuccess ? Icons.check_circle : Icons.error;
    final message =
        isSuccess ? provider.successMessage : provider.errorMessage;

    return Positioned(
      bottom: 80,
      left: 16,
      right: 16,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(12),
        color: color,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 18),
                onPressed: provider.resetStatus,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
