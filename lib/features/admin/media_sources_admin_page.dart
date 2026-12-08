import 'package:material_ui/material_ui.dart';
import '../../core/services/media_sources_service.dart';

class MediaSourcesAdminPage extends StatefulWidget {
  const MediaSourcesAdminPage({super.key});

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
        title: const Text('Nouvelle source média'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: slugCtrl,
              decoration: const InputDecoration(labelText: 'Slug (ex: frandroid)'),
            ),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nom affiché'),
            ),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Présentation'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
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
            child: const Text('Créer'),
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
        title: Text('Publier une fiche (${src.name})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Titre'),
            ),
            TextField(
              controller: excerptCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Court extrait'),
            ),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(labelText: 'Lien source'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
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
            child: const Text('Publier'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    excerptCtrl.dispose();
    urlCtrl.dispose();
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fiche média publiée dans Découvrir !')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Administration — Sources Médias')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createSourceDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ajouter source'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sources.isEmpty
              ? const Center(child: Text('Aucune source média configurée.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _sources.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final s = _sources[idx];
                    return Card(
                      child: ListTile(
                        title: Text(
                          s.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('${s.slug} • ${s.apiType}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Publier une fiche test',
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
                ),
    );
  }
}
