import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
import 'image_editor_page.dart';

class PostComposerPage extends StatefulWidget {
  final PostType initialType;
  final String? initialTitle;
  final String? initialBody;
  final String? linkedCourseId;
  final String? initialAlgoSnippet;
  final String? groupId;
  final String? groupName;

  const PostComposerPage({
    super.key,
    this.initialType = PostType.discovery,
    this.initialTitle,
    this.initialBody,
    this.linkedCourseId,
    this.initialAlgoSnippet,
    this.groupId,
    this.groupName,
  });

  @override
  State<PostComposerPage> createState() => _PostComposerPageState();
}

class _PostComposerPageState extends State<PostComposerPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  final _algoCtrl = TextEditingController();

  late PostType _postType;
  PostAudience _audience = PostAudience.public;
  bool _showAlgoField = false;
  Uint8List? _imageBytes;
  String? _imageName;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _postType = widget.initialType;
    if (widget.groupId != null) {
      _audience = PostAudience.group;
    }
    _titleCtrl = TextEditingController(text: widget.initialTitle ?? '');
    _bodyCtrl = TextEditingController(text: widget.initialBody ?? '');
    if (widget.initialAlgoSnippet != null &&
        widget.initialAlgoSnippet!.trim().isNotEmpty) {
      _algoCtrl.text = widget.initialAlgoSnippet!;
      _showAlgoField = true;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _algoCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Image limitée à 5 Mo maximum.')),
        );
      }
      return;
    }
    setState(() {
      _imageBytes = bytes;
      _imageName = file.name;
    });
  }

  Future<void> _editCurrentImage() async {
    if (_imageBytes == null) return;
    final edited = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => ImageEditorPage(imageBytes: _imageBytes!),
      ),
    );
    if (edited != null && mounted) {
      setState(() {
        _imageBytes = edited;
        final base = (_imageName ?? 'image').replaceAll(RegExp(r'\.[^.]+$'), '');
        _imageName = '$base.png';
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    setState(() => _submitting = true);
    try {
      final created = await SocialPostsService.createPost(
        postType: _postType,
        title: _titleCtrl.text,
        body: _bodyCtrl.text,
        audience: _audience,
        imageBytes: _imageBytes,
        imageFileName: _imageName,
        linkedCourseId: widget.linkedCourseId,
        algoSnippet: _showAlgoField ? _algoCtrl.text : null,
        groupId: widget.groupId,
      );
      if (mounted) Navigator.pop(context, created);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ngenouBgColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: const Text(
          'Nouvelle publication',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Publier'),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                NgenouCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Intention',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      NgenouPillTabs(
                        labels: PostType.values.map((t) => t.label).toList(),
                        selectedIndex: _postType.index,
                        scrollable: true,
                        onChanged: (idx) =>
                            setState(() => _postType = PostType.values[idx]),
                      ),
                      const SizedBox(height: 16),
                      if (widget.groupId != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .primaryColor
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.groups_rounded,
                                size: 18,
                                color: Theme.of(context).primaryColor,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Publication dans : ${widget.groupName ?? 'Groupe'}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'Audience',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        NgenouPillTabs(
                          labels: const ['Public', 'Amis', 'Privé'],
                          selectedIndex: switch (_audience) {
                            PostAudience.public => 0,
                            PostAudience.friends => 1,
                            _ => 2,
                          },
                          onChanged: (idx) => setState(() {
                            _audience = switch (idx) {
                              0 => PostAudience.public,
                              1 => PostAudience.friends,
                              _ => PostAudience.private,
                            };
                          }),
                        ),
                        if (_audience == PostAudience.friends) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'Visible uniquement par vos amis — non repartageable.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _titleCtrl,
                  decoration: ngenouInputDecoration(
                    context,
                    labelText: 'Titre (optionnel)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bodyCtrl,
                  maxLines: 5,
                  decoration: ngenouInputDecoration(
                    context,
                    labelText: 'Partage une idée, question ou découverte...',
                  ).copyWith(alignLabelWithHint: true),
                  validator: (v) {
                    if (v == null || v.trim().length < 3) {
                      return 'Écris au moins quelques mots.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(_imageName ?? 'Ajouter une image'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _showAlgoField = !_showAlgoField),
                      icon: const Icon(Icons.code_rounded, size: 18),
                      label: Text(
                        _showAlgoField
                            ? 'Masquer le code algo'
                            : 'Joindre un extrait algo',
                      ),
                    ),
                  ],
                ),
                if (_imageBytes != null) ...[
                  const SizedBox(height: 12),
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 300),
                          child: Image.memory(
                            _imageBytes!,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.icon(
                              onPressed: _editCurrentImage,
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: const Text('Éditer / Annoter'),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.black.withValues(alpha: 0.65),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black.withValues(alpha: 0.65),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => setState(() {
                                _imageBytes = null;
                                _imageName = null;
                              }),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                if (_showAlgoField) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _algoCtrl,
                    maxLines: 4,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: ngenouInputDecoration(
                      context,
                      labelText: 'Extrait de code / pseudo-code',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
