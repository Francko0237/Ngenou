import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import '../../../core/design/design_system.dart';
import '../../../core/widgets/app_empty_state.dart';

/// Lecteur PDF intégré, épuré et multi-plateforme (Windows, Web, mobile)
/// permettant de consulter un document PDF sans quitter l'application.
class InAppPdfViewerPage extends StatefulWidget {
  final String url;
  final String title;

  const InAppPdfViewerPage({
    super.key,
    required this.url,
    required this.title,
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
    try {
      final res = await http
          .get(Uri.parse(widget.url))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.bodyBytes.isNotEmpty) {
        if (mounted) {
          setState(() {
            _pdfBytes = res.bodyBytes;
            _loading = false;
          });
        }
      } else {
        throw Exception('Impossible de charger le PDF (${res.statusCode}).');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Impossible de charger ce document PDF. Vérifiez votre connexion.';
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
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Chargement du document PDF...'),
                ],
              ),
            )
          : _error != null || _pdfBytes == null
          ? AppEmptyState(
              icon: Icons.picture_as_pdf_outlined,
              title: 'Document indisponible',
              subtitle: _error ?? 'Document introuvable.',
              actionLabel: 'Réessayer',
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
