import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';

/// Hasil parsing deep link.
///
/// - [DeepLinkPrint]: siap dicetak
/// - [DeepLinkError]: request ditolak (payload kosong/oversize/template tak dikenal)
/// - `null`: URI diabaikan diam-diam (bukan scheme/host kita)
sealed class DeepLinkResult {}

class DeepLinkPrint extends DeepLinkResult {
  final String text;
  final String charset;
  DeepLinkPrint({required this.text, required this.charset});
}

class DeepLinkError extends DeepLinkResult {
  final String message;
  DeepLinkError(this.message);
}

/// Service untuk handle Deep Link dari aplikasi KasirToko.
///
/// Format URL:
/// - `myprinter://print?charset=utf-8&text=ISI_STRUK_ENCODED`
/// - `myprinter://tpl?name=NAMA_TEMPLATE&field1=nil1&...`
///   (body template berisi placeholder `{{field1}}`)
class DeepLinkService {
  /// Batas ampan payload teks (URL punya limit praktis ~2k–8k char).
  static const int maxPayloadLength = 8000;

  final _appLinks = AppLinks();
  StreamSubscription? _linkSubscription;

  /// Callback saat ada request print dari deep link
  Function(String text, String? charset)? onPrintRequest;

  /// Panggil di initState widget utama
  Future<void> init({
    required Function(String text, String? charset) onPrintRequest,
    Map<String, String> Function()? templatesProvider,
  }) async {
    this.onPrintRequest = onPrintRequest;

    // Handle warm start (app sudah buka, deep link masuk)
    _linkSubscription = _appLinks.uriLinkStream.listen(
      (Uri? uri) {
        if (uri != null) {
          final result =
              parse(uri, templates: templatesProvider?.call() ?? const {});
          if (result is DeepLinkPrint) {
            this.onPrintRequest?.call(result.text, result.charset);
          } else if (result is DeepLinkError) {
            debugPrint('[DeepLink] Ditolak: ${result.message}');
            this.onPrintRequest?.call('ERROR: ${result.message}', null);
          }
        }
      },
      onError: (err) => debugPrint('[DeepLink] Error: $err'),
    );
  }

  /// Parser murni (tanpa I/O) — mudah di-unit-test.
  ///
  /// Return [DeepLinkPrint] / [DeepLinkError], atau null bila URI bukan
  /// milik app ini (scheme salah / host tidak dikenal).
  @visibleForTesting
  static DeepLinkResult? parse(
    Uri uri, {
    Map<String, String> templates = const {},
  }) {
    if (uri.scheme != 'myprinter') return null;

    final path = uri.host.isNotEmpty ? uri.host : uri.path;

    switch (path) {
      case 'print':
      case '':
        final rawText = uri.queryParameters['text'];
        final charset = uri.queryParameters['charset'] ?? 'utf-8';

        // queryParameters sudah ter-decode (%XX dan '+' → spasi),
        // JANGAN decode ulang — double-decode merusak teks berisi literal '%'.
        if (rawText == null || rawText.isEmpty) {
          return DeepLinkError('Payload teks kosong');
        }

        if (rawText.length > maxPayloadLength) {
          return DeepLinkError(
            'Struk terlalu besar (${rawText.length} karakter). '
            'Maksimum $maxPayloadLength karakter.',
          );
        }

        return DeepLinkPrint(text: rawText, charset: charset);

      case 'tpl':
        final name = uri.queryParameters['name'];
        if (name == null || name.isEmpty) {
          return DeepLinkError('Parameter template "name" kosong');
        }
        final body = templates[name];
        if (body == null) {
          return DeepLinkError('Template "$name" tidak ditemukan');
        }
        final charset = uri.queryParameters['charset'] ?? 'utf-8';
        // Nilai placeholder = semua query param selain name/charset.
        final values = <String, String>{...uri.queryParameters}
          ..remove('name')
          ..remove('charset');
        final text = renderTemplate(body, values);
        if (text.length > maxPayloadLength) {
          return DeepLinkError(
            'Hasil template melebihi batas (${text.length} > $maxPayloadLength)',
          );
        }
        return DeepLinkPrint(text: text, charset: charset);

      default:
        // Host tidak dikenal — bukan urusan kita.
        return null;
    }
  }

  /// Render placeholder `{{nama}}` dengan nilai dari map.
  /// Placeholder tanpa nilai diganti string kosong.
  @visibleForTesting
  static String renderTemplate(String body, Map<String, String> values) {
    return body.replaceAllMapped(
      RegExp(r'\{\{\s*(\w+)\s*\}\}'),
      (m) => values[m.group(1)] ?? '',
    );
  }

  void dispose() {
    _linkSubscription?.cancel();
    _linkSubscription = null;
  }
}
