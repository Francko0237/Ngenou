import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/design/design_system.dart';
import '../../core/services/auth_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';

class TeacherRequestsAdminPage extends StatefulWidget {
  const TeacherRequestsAdminPage({super.key});

  @override
  State<TeacherRequestsAdminPage> createState() =>
      _TeacherRequestsAdminPageState();
}

class _TeacherRequestsAdminPageState extends State<TeacherRequestsAdminPage> {
  bool _loading = true;
  Object? _error;
  List<Map<String, dynamic>> _requests = [];
  String _filter = 'pending';

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AuthService.getTeacherRequestsForAdmin();
      if (mounted) {
        setState(() {
          _requests = rows;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _openDocument(Map<String, dynamic> req) async {
    final path = req['document_path'] as String?;
    final name = req['document_name'] as String? ?? 'justificatif';
    if (path == null || path.isEmpty) return;

    try {
      final signedUrl = await AuthService.getTeacherDocumentSignedUrl(path);
      if (!mounted) return;

      final isPdf = name.toLowerCase().endsWith('.pdf');
      if (isPdf) {
        final uri = Uri.parse(signedUrl);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: Text(name, overflow: TextOverflow.ellipsis),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      tooltip: 'Ouvrir dans le navigateur',
                      icon: const Icon(Icons.open_in_new_rounded),
                      onPressed: () => launchUrl(
                        Uri.parse(signedUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Expanded(
                  child: InteractiveViewer(
                    child: Image.network(
                      signedUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Center(
                        child: Text('Impossible d\'afficher l\'image.'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _handleReview(
    Map<String, dynamic> req, {
    required bool approve,
  }) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve ? 'Approuver l\'enseignant ?' : 'Refuser la demande ?',
        ),
        content: TextField(
          controller: noteController,
          decoration: const InputDecoration(
            labelText: 'Note (optionnel)',
            hintText: 'Commentaire interne ou motif...',
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(approve ? 'Approuver' : 'Refuser'),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true) return;

    try {
      await AuthService.reviewTeacherRequest(
        requestId: req['id'].toString(),
        approve: approve,
        note: note.isEmpty ? null : note,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve
                  ? 'Compte promu enseignant avec succès.'
                  : 'Demande refusée.',
            ),
            backgroundColor: approve ? const Color(0xFF2ECC71) : Colors.orange,
          ),
        );
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filtered = _requests
        .where((r) => _filter == 'all' || r['status'] == _filter)
        .toList();
    const filterKeys = ['pending', 'approved', 'rejected'];
    const filterLabels = ['En attente', 'Approuvées', 'Refusées'];

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          'Administration — Enseignants',
          style: context.text.titleLarge,
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadRequests,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 10,
                ),
                child: AppTabBar(
                  labels: filterLabels,
                  selectedIndex: filterKeys.indexOf(_filter),
                  scrollable: false,
                  onChanged: (idx) => setState(() => _filter = filterKeys[idx]),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? NgenouErrorView(error: _error!, onRetry: _loadRequests)
                        : filtered.isEmpty
                            ? const AppEmptyState(
                                icon: Icons.verified_user_outlined,
                                title: 'Aucune demande',
                                subtitle:
                                    'Aucune demande de statut enseignant dans cette catégorie.',
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final req = filtered[index];
                                  final status = req['status'] as String? ?? '';
                                  final docPath =
                                      req['document_path'] as String?;
                                  final docName =
                                      req['document_name'] as String?;
                                  final subjects =
                                      req['subject_areas'] as String?;

                                  return AppCard(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          req['full_name'] as String? ??
                                              'Utilisateur',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (subjects != null &&
                                          subjects.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Matières : $subjects',
                                          style: context.text.bodyMedium,
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Text(req['motivation'] as String? ?? ''),
                                      if (docPath != null &&
                                          docPath.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        OutlinedButton.icon(
                                          onPressed: () => _openDocument(req),
                                          icon: const Icon(
                                            Icons.attachment_rounded,
                                          ),
                                          label: Text(
                                            'Voir justificatif (${docName ?? 'fichier'})',
                                          ),
                                        ),
                                      ],
                                      if (status == 'pending') ...[
                                        const SizedBox(height: 12),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            OutlinedButton(
                                              onPressed: () => _handleReview(
                                                req,
                                                approve: false,
                                              ),
                                              child: const Text('Refuser'),
                                            ),
                                            const SizedBox(width: 10),
                                            FilledButton(
                                              onPressed: () => _handleReview(
                                                req,
                                                approve: true,
                                              ),
                                              child: const Text('Approuver'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
