import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/services/social_posts_service.dart';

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nouvelle publication'),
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
                const Text(
                  'Intention',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PostType.values.map((t) {
                    return ChoiceChip(
                      label: Text(t.label),
                      selected: _postType == t,
                      onSelected: (_) => setState(() => _postType = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                if (widget.groupId != null) ...[
                  Chip(
                    avatar: const Icon(Icons.groups_rounded, size: 18),
                    label: Text(
                      'Publication dans le groupe : ${widget.groupName ?? 'Groupe'}',
                    ),
                  ),
                ] else ...[
                  const Text(
                    'Audience',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<PostAudience>(
                    segments: const [
                      ButtonSegment(
                        value: PostAudience.public,
                        icon: Icon(Icons.public_rounded, size: 16),
                        label: Text('Public'),
                      ),
                      ButtonSegment(
                        value: PostAudience.friends,
                        icon: Icon(Icons.group_outlined, size: 16),
                        label: Text('Amis'),
                      ),
                      ButtonSegment(
                        value: PostAudience.private,
                        icon: Icon(Icons.lock_outline_rounded, size: 16),
                        label: Text('Privé'),
                      ),
                    ],
                    selected: {_audience},
                    onSelectionChanged: (s) =>
                        setState(() => _audience = s.first),
                  ),
                  if (_audience == PostAudience.friends) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Visible uniquement par vos amis — non repartageable.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Titre (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bodyCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Partage une idée, question ou découverte...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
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
                    alignment: Alignment.topRight,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _imageBytes!,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      IconButton.filled(
                        onPressed: () => setState(() {
                          _imageBytes = null;
                          _imageName = null;
                        }),
                        icon: const Icon(Icons.close_rounded, size: 18),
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
                    decoration: const InputDecoration(
                      labelText: 'Extrait de code / pseudo-code',
                      border: OutlineInputBorder(),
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
