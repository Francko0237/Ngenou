import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/media_sources_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';

class MediaSourcesAdminPage extends StatefulWidget {
  final bool embedded;
  const MediaSourcesAdminPage({super.key, this.embedded = false});

  @override
  State<MediaSourcesAdminPage> createState() => _MediaSourcesAdminPageState();
}

class _MediaSourcesAdminPageState extends State<MediaSourcesAdminPage> {
  bool _loading = true;
  List<MediaSourceItem> _sources = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await MediaSourcesService.fetchAllSourcesAdmin();
      if (mounted) {
        setState(() {
          _sources = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createSourceDialog() async {
    final slugCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('admin.media_new_source_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: slugCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_slug_label'),
              ),
            ),
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_name_label'),
              ),
            ),
            TextField(
              controller: descCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_desc_label'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () async {
              if (slugCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) {
                return;
              }
              await MediaSourcesService.createSourceAdmin(
                slug: slugCtrl.text,
                name: nameCtrl.text,
                description: descCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(ctx.tRead('admin.media_create_action')),
          ),
        ],
      ),
    );
    slugCtrl.dispose();
    nameCtrl.dispose();
    descCtrl.dispose();
    if (ok == true) _load();
  }

  Future<void> _publishArticleDialog(MediaSourceItem src) async {
    final titleCtrl = TextEditingController();
    final excerptCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          ctx.tRead('admin.media_publish_title', {'name': src.name}),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_article_title_label'),
              ),
            ),
            TextField(
              controller: excerptCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_article_excerpt_label'),
              ),
            ),
            TextField(
              controller: urlCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('admin.media_article_url_label'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await MediaSourcesService.publishTestArticleAdmin(
                sourceId: src.id,
                title: titleCtrl.text,
                excerpt: excerptCtrl.text,
                externalUrl: urlCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(ctx.tRead('common.publish')),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    excerptCtrl.dispose();
    urlCtrl.dispose();
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tRead('admin.media_published_snack'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final listOrEmpty = _loading
        ? const Center(child: CircularProgressIndicator())
        : _sources.isEmpty
        ? AppEmptyState(
            icon: Icons.newspaper_rounded,
            title: context.t('admin.media_empty_title'),
            subtitle: context.t('admin.media_empty_sub'),
          )
        : ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: _sources.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, idx) {
              final s = _sources[idx];
              return AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.name, style: context.text.titleSmall),
                  subtitle: Text(
                    '${s.slug} • ${s.apiType}',
                    style: context.text.bodySmall,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: context.t('admin.media_publish_test_tooltip'),
                        icon: const Icon(Icons.post_add_rounded),
                        onPressed: () => _publishArticleDialog(s),
                      ),
                      Switch(
                        value: s.isActive,
                        onChanged: (v) async {
                          await MediaSourcesService.toggleSourceActiveAdmin(
                            s.id,
                            v,
                          );
                          _load();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );

    if (widget.embedded) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Row(
                  children: [
                    Text(
                      context.t('admin.media_page_title'),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: context.t('common.refresh'),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: _load,
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: _createSourceDialog,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(context.t('admin.media_add_source_fab')),
                    ),
                  ],
                ),
              ),
              Expanded(child: listOrEmpty),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('admin.media_page_title'),
          style: context.text.titleLarge,
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createSourceDialog,
        icon: const Icon(Icons.add_rounded),
        label: Text(context.t('admin.media_add_source_fab')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: listOrEmpty,
        ),
      ),
    );
  }
}
