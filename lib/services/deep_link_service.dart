import 'dart:async';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';

/// Service untuk handle Deep Link dari aplikasi KasirToko
/// Format URL: myprinter://print?charset=utf-8&text=ISI_STRUK_ENCODED
class DeepLinkService {
  final _appLinks = AppLinks();
  StreamSubscription? _linkSubscription;

  /// Callback saat ada request print dari deep link
  Function(String text, String? charset)? onPrintRequest;

  /// Panggil di initState widget utama
  Future<void> init({
    required Function(String text, String? charset) onPrintRequest,
  }) async {
    this.onPrintRequest = onPrintRequest;

    // Handle warm start (app sudah buka, deep link masuk)
    _linkSubscription = _appLinks.uriLinkStream.listen(
      (Uri? uri) {
        if (uri != null) _handleUri(uri);
      },
      onError: (err) => debugPrint('[DeepLink] Error: $err'),
    );
  }

  void _handleUri(Uri uri) {
    debugPrint('[DeepLink] Received URI: $uri');

    if (uri.scheme != 'myprinter') return;

    final path = uri.host.isNotEmpty ? uri.host : uri.path;
    
    switch (path) {
      case 'print':
      case '':
        final rawText = uri.queryParameters['text'];
        final charset = uri.queryParameters['charset'] ?? 'utf-8';

        if (rawText != null && rawText.isNotEmpty) {
          try {
            final text = Uri.decodeComponent(rawText);
            onPrintRequest?.call(text, charset);
          } catch (e) {
            onPrintRequest?.call(rawText, charset);
          }
        }
        break;
    }
  }

  void dispose() {
    _linkSubscription?.cancel();
    _linkSubscription = null;
  }
}
