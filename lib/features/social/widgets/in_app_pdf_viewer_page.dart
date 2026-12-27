import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/services/media_offline_cache_service.dart';
import '../../../core/widgets/app_empty_state.dart';

/// Lecteur PDF intégré, épuré, cache-first et multi-plateforme (Windows, Web, mobile)
/// permettant de consulter un document PDF sans quitter l'application — même hors-ligne
/// une fois téléchargé.
class InAppPdfViewerPage extends StatefulWidget {
  final String url;
  final String title;

  /// Clé de cache optionnelle (utile lorsque [url] est une URL signée temporaire).
  final String? cacheKey;

  /// Résolveur d'URL asynchrone optionnel appelé uniquement si le PDF n'est pas
  /// encore présent dans le cache local.
  final Future<String> Function()? resolveUrl;

  const InAppPdfViewerPage({
    super.key,
    required this.url,
    required this.title,
    this.cacheKey,
    this.resolveUrl,
  });

  @override
  State<InAppPdfViewerPage> createState() => _InAppPdfViewerPageState();
}

class _InAppPdfViewerPageState extends State<InAppPdfViewerPage> {
  Uint8List? _pdfBytes;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final effectiveKey =
        (widget.cacheKey != null && widget.cacheKey!.trim().isNotEmpty)
        ? widget.cacheKey!.trim()
        : widget.url.trim();

    try {
      // 1. Disque local d'abord (instantané en ligne ET 100 % hors-ligne)
      if (!kIsWeb && effectiveKey.isNotEmpty) {
        final existingPath = await MediaOfflineCacheService.instance
            .getExistingLocalPath(effectiveKey, fileName: widget.title);
        if (existingPath != null) {
          final bytes = await File(existingPath).readAsBytes();
          if (bytes.isNotEmpty) {
            if (mounted) {
              setState(() {
                _pdfBytes = bytes;
                _loading = false;
              });
            }
            return;
          }
        }
      }

      // 2. Absent du cache local : résoudre l'URL si nécessaire puis télécharger
      final targetUrl = widget.resolveUrl != null
          ? await widget.resolveUrl!()
          : widget.url;
      if (targetUrl.trim().isEmpty) {
        throw Exception(AppL10n.tr('common.connect_internet_required'));
      }

      if (!kIsWeb) {
        final downloadedPath = await MediaOfflineCacheService.instance
            .getOrDownload(
              targetUrl,
              cacheKey: effectiveKey.isNotEmpty ? effectiveKey : targetUrl,
              fileName: widget.title,
            );
        if (downloadedPath != null) {
          final bytes = await File(downloadedPath).readAsBytes();
          if (bytes.isNotEmpty) {
            if (mounted) {
              setState(() {
                _pdfBytes = bytes;
                _loading = false;
              });
            }
            return;
          }
        }
        throw Exception(AppL10n.tr('common.connect_internet_required'));
      }

      // 3. Web fallback
      final res = await http
          .get(Uri.parse(targetUrl))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.isNotEmpty) {
        if (mounted) {
          setState(() {
            _pdfBytes = res.bodyBytes;
            _loading = false;
          });
        }
      } else {
        throw Exception(
          AppL10n.tr('social_chat.pdf_load_error_status', {
            'status': '${res.statusCode}',
          }),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = AppL10n.tr('common.connect_internet_required');
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.cardSurface,
        elevation: 0,
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium,
        ),
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(context.t('social_chat.pdf_loading')),
                ],
              ),
            )
          : _error != null || _pdfBytes == null
          ? AppEmptyState(
              icon: Icons.picture_as_pdf_outlined,
              title: context.t('social_chat.pdf_unavailable'),
              subtitle: _error ?? context.t('social_chat.pdf_not_found'),
              actionLabel: context.t('common.retry'),
              onAction: _loadPdf,
            )
          : PdfPreview(
              build: (_) async => _pdfBytes!,
              pdfFileName: widget.title,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              allowPrinting: true,
              allowSharing: true,
              loadingWidget: const Center(child: CircularProgressIndicator()),
            ),
    );
  }
}
