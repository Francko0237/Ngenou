import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_text_field.dart';
import '../social/public_profile_page.dart';

class CatalogueCoursesPage extends StatefulWidget {
  const CatalogueCoursesPage({super.key});

  @override
  State<CatalogueCoursesPage> createState() => _CatalogueCoursesPageState();
}

class _CatalogueCoursesPageState extends State<CatalogueCoursesPage> {
  String _selectedLevel = 'all';
  final TextEditingController _searchController = TextEditingController();
  List<TeacherCourseItem> _courses = [];
  bool _isLoading = true;
  String? _errorMessage;
  final Set<String> _downloadingCourseIds = {};

  final List<_LevelFilter> _levels = const [
    _LevelFilter('all', 'Tous les niveaux'),
    _LevelFilter('primaire', 'Primaire'),
    _LevelFilter('secondaire', 'Secondaire'),
    _LevelFilter('superieur', 'Supérieur'),
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await TeacherCoursesService.fetchCatalog(
        schoolLevel: _selectedLevel == 'all' ? null : _selectedLevel,
        searchQuery: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );
      if (mounted) {
        setState(() {
          _courses = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _courses = [];
          _isLoading = false;
          _errorMessage =
              "Impossible de contacter le serveur.\nVérifiez votre connexion Internet.";
        });
      }
    }
  }

  Future<void> _downloadCourse(TeacherCourseItem course) async {
    final c = context.colors;
    final customProvider = context.read<CustomCoursesProvider>();
    if (customProvider.modules.any((m) => m.matiere.id == course.matiereId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ce cours est déjà installé sur votre appareil.'),
        ),
      );
      return;
    }
    setState(() => _downloadingCourseIds.add(course.id));
    try {
      TeacherCoursesService.markAsPublic(course.matiereId);
      final package = course.toPackage();
      final err = await customProvider.importCourse(package);
      if (err != null) {
        throw Exception(err);
      }
      await TeacherCoursesService.incrementDownloads(course.id);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        final ctrl = messenger.showSnackBar(
          SnackBar(
            backgroundColor: c.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            dismissDirection: DismissDirection.horizontal,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            content: Text('Cours "${course.titre}" téléchargé avec succès !'),
            action: SnackBarAction(
              label: 'Ouvrir',
              textColor: c.onPrimary,
              onPressed: () => context.push('/cours/${course.matiereId}'),
            ),
          ),
        );
        Future.delayed(const Duration(seconds: 4), ctrl.close);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: c.error,
            content: Text('Erreur lors du téléchargement : $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingCourseIds.remove(course.id));
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final provider = context.watch<CustomCoursesProvider>();

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text('Cours publics', style: context.text.titleLarge),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualiser',
            onPressed: _loadCatalog,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ── Barre de recherche + Filtres ────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Column(
                children: [
                  // Champ de recherche
                  AppTextField(
                    controller: _searchController,
                    hintText: 'Rechercher un cours…',
                    prefixIcon: Icons.search_rounded,
                    onSubmitted: (_) => _loadCatalog(),
                    onChanged: (_) => setState(() {}),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: c.textSecondary,
                              size: 18,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              _loadCatalog();
                            },
                          )
                        : null,
                  ),
                  const SizedBox(height: 10),

                  // Filtres de niveau
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _levels.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final lvl = _levels[i];
                        return AppChip(
                          label: lvl.label,
                          selected: _selectedLevel == lvl.key,
                          showCheck: false,
                          onTap: () {
                            setState(() => _selectedLevel = lvl.key);
                            _loadCatalog();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // ── Contenu ─────────────────────────────────────────────────────
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                  ? AppEmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: 'Connexion impossible',
                      subtitle: _errorMessage!,
                      actionLabel: 'Réessayer',
                      onAction: _loadCatalog,
                    )
                  : _courses.isEmpty
                  ? const AppEmptyState(
                      icon: Icons.menu_book_rounded,
                      title: 'Aucun cours trouvé',
                      subtitle:
                          'Les cours publiés par les enseignants apparaîtront ici.',
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final cols = w > 1400
                            ? 4
                            : w > 1050
                            ? 3
                            : w > 650
                            ? 2
                            : 1;
                        final hPad = w > AppBreakpoints.largeDesktop
                            ? w * 0.08
                            : w > 800
                            ? w * 0.05
                            : 16.0;

                        if (cols == 1) {
                          return ListView.builder(
                            padding: EdgeInsets.symmetric(
                              horizontal: hPad,
                              vertical: 6,
                            ),
                            itemCount: _courses.length,
                            itemBuilder: (context, i) {
                              final course = _courses[i];
                              final isInstalled = provider.modules.any(
                                (m) => m.matiere.id == course.matiereId,
                              );
                              final isDownloading = _downloadingCourseIds
                                  .contains(course.id);
                              return _CourseCard(
                                course: course,
                                isInstalled: isInstalled,
                                isDownloading: isDownloading,
                                isGrid: false,
                                onDownload: () => _downloadCourse(course),
                                onOpen: () =>
                                    context.push('/cours/${course.matiereId}'),
                              );
                            },
                          );
                        }

                        final colW = (w - 2 * hPad - (cols - 1) * 14.0) / cols;
                        final ratio = (colW / 365.0).clamp(0.60, 2.0);

                        return GridView.builder(
                          padding: EdgeInsets.symmetric(
                            horizontal: hPad,
                            vertical: 6,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                                childAspectRatio: ratio,
                              ),
                          itemCount: _courses.length,
                          itemBuilder: (context, i) {
                            final course = _courses[i];
                            final isInstalled = provider.modules.any(
                              (m) => m.matiere.id == course.matiereId,
                            );
                            final isDownloading = _downloadingCourseIds
                                .contains(course.id);
                            return _CourseCard(
                              course: course,
                              isInstalled: isInstalled,
                              isDownloading: isDownloading,
                              isGrid: true,
                              onDownload: () => _downloadCourse(course),
                              onOpen: () =>
                                  context.push('/cours/${course.matiereId}'),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Card cours ────────────────────────────────────────────────────────────────

class _CourseCard extends StatelessWidget {
  final TeacherCourseItem course;
  final bool isInstalled, isDownloading, isGrid;
  final VoidCallback onDownload, onOpen;

  const _CourseCard({
    required this.course,
    required this.isInstalled,
    required this.isDownloading,
    required this.isGrid,
    required this.onDownload,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final couleur = CustomCoursePackage.colorFromHex(course.couleur);
    final icone = CustomCoursePackage.iconFromKey(course.icone);

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Titre
        Text(
          course.titre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        // Enseignant (cliquable → profil public)
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PublicProfilePage(
                  userId: course.teacherId,
                  initialName: course.teacherName,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 8,
                  backgroundColor: c.primary.withValues(alpha: 0.2),
                  child: Icon(Icons.person, size: 10, color: c.primary),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Par ${course.teacherName}',
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                Icon(Icons.verified_rounded, size: 12, color: c.info),
              ],
            ),
          ),
        ),
        const SizedBox(height: 5),
        // Description
        if (course.description.isNotEmpty) ...[
          Text(
            course.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.35,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
        ],
        if (isGrid) const Spacer() else const SizedBox(height: 8),
        // Stats
        Row(
          children: [
            _Pill(
              icon: Icons.schedule_rounded,
              label: '${course.durationMinutes} min',
            ),
            const SizedBox(width: 7),
            _Pill(
              icon: Icons.download_done_rounded,
              label: '${course.downloadsCount}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Bouton
        if (isInstalled)
          AppButton(
            label: 'Installé — Ouvrir',
            icon: Icons.check_circle_rounded,
            variant: AppButtonVariant.outlined,
            color: c.success,
            fullWidth: true,
            onPressed: onOpen,
          )
        else
          AppButton(
            label: isDownloading ? 'En cours…' : 'Télécharger',
            icon: Icons.download_rounded,
            loading: isDownloading,
            fullWidth: true,
            onPressed: isDownloading ? null : onDownload,
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: isGrid ? 0 : 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: isInstalled ? onOpen : (isDownloading ? null : onDownload),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cover 120px
              SizedBox(
                height: 120,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Cover(course: course, couleur: couleur, icone: icone),
                    // Gradient overlay
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppBrandPalette.shadow.withValues(alpha: 0.25),
                              AppBrandPalette.shadow.withValues(alpha: 0),
                              AppBrandPalette.shadow.withValues(alpha: 0.6),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Badges niveau + classe
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Row(
                        children: [
                          _Tag(
                            label: course.schoolLevel.toUpperCase(),
                            color: c.warning,
                          ),
                          if (course.classe != null &&
                              course.classe!.trim().isNotEmpty) ...[
                            const SizedBox(width: 5),
                            _Tag(label: course.classe!.trim(), color: c.info),
                          ],
                        ],
                      ),
                    ),
                    // Badge Public
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: c.success,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.public,
                              size: 10,
                              color: AppBrandPalette.onGradient,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Public',
                              style: context.text.labelSmall?.copyWith(
                                fontSize: 9.5,
                                color: AppBrandPalette.onGradient,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Matière en bas
                    Positioned(
                      bottom: 8,
                      left: 10,
                      right: 10,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: AppBrandPalette.onGradient.withValues(
                                alpha: 0.2,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              icone,
                              size: 13,
                              color: AppBrandPalette.onGradient,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              course.matiereNom.isNotEmpty
                                  ? course.matiereNom
                                  : course.titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: AppBrandPalette.onGradient,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                    color: AppBrandPalette.shadow.withValues(
                                      alpha: 0.54,
                                    ),
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Corps
              if (isGrid)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: body,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: body,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Cover image ───────────────────────────────────────────────────────────────

class _Cover extends StatelessWidget {
  final TeacherCourseItem course;
  final Color couleur;
  final IconData icone;

  const _Cover({
    required this.course,
    required this.couleur,
    required this.icone,
  });

  @override
  Widget build(BuildContext context) {
    final url = course.coverImageUrl;
    if (url != null && url.isNotEmpty) {
      if (url.startsWith('data:image')) {
        try {
          final ci = url.indexOf(',');
          return Image.memory(
            base64Decode(ci != -1 ? url.substring(ci + 1) : url),
            fit: BoxFit.cover,
          );
        } catch (_) {}
      } else if (url.startsWith('http')) {
        return Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      } else if (url.startsWith('assets/')) {
        return Image.asset(url, fit: BoxFit.cover);
      } else {
        return Image.file(
          File(url),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      }
    }
    return _fallback();
  }

  Widget _fallback() => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          couleur,
          couleur.withValues(alpha: 0.6),
          AppBrandPalette.onLightSurface,
        ],
      ),
    ),
    child: Center(
      child: Icon(
        icone,
        size: 52,
        color: AppBrandPalette.onGradient.withValues(alpha: 0.22),
      ),
    ),
  );
}

// ── Widgets utilitaires ───────────────────────────────────────────────────────

class _LevelFilter {
  final String key, label;
  const _LevelFilter(this.key, this.label);
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(7),
      boxShadow: [
        BoxShadow(
          color: AppBrandPalette.shadow.withValues(alpha: 0.18),
          blurRadius: 3,
        ),
      ],
    ),
    child: Text(
      label,
      style: context.text.labelSmall?.copyWith(
        color: AppBrandPalette.onGradient,
        fontSize: 9.5,
        letterSpacing: 0.2,
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: c.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.text.bodySmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
