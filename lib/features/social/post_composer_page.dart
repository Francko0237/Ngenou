import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_post.dart';
import '../../core/services/permission_rationale_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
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
    if (widget.groupId != null) _audience = PostAudience.group;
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
    final allowed = await PermissionRationaleService.confirmIfNeeded(
      context,
      AppPermissionKind.files,
    );
    if (!allowed || !mounted) return;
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
          SnackBar(
            content: Text(context.tRead('social_posts.composer_image_max_5mb')),
          ),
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
        final base = (_imageName ?? 'image').replaceAll(
          RegExp(r'\.[^.]+$'),
          '',
        );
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

  String _postTypeLabel(BuildContext context, PostType type) {
    return switch (type) {
      PostType.question => context.t('social_posts.type_question'),
      PostType.discovery => context.t('social_posts.type_discovery'),
      PostType.projectShowcase => context.t('social_posts.type_project_showcase'),
      PostType.discussion => context.t('social_posts.type_discussion'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('social_posts.composer_title'),
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm + 4),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.t('common.publish')),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg - 4),
              children: [
                // ── Type & Audience ────────────────────────────────────────
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t('social_posts.composer_intention'),
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      AppTabBar(
                        labels: PostType.values
                            .map((t) => _postTypeLabel(context, t))
                            .toList(),
                        selectedIndex: _postType.index,
                        scrollable: true,
                        onChanged: (idx) =>
                            setState(() => _postType = PostType.values[idx]),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (widget.groupId != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm + 4,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: c.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.groups_rounded,
                                size: 18,
                                color: c.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: Text(
                                  context.t(
                                    'social_posts.composer_group_prefix',
                                    {
                                      'name': widget.groupName ??
                                          context.t(
                                            'social_posts.composer_group_fallback',
                                          ),
                                    },
                                  ),
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: c.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Text(
                          context.t('social_posts.composer_audience'),
                          style: context.text.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.sm + 2),
                        AppTabBar(
                          labels: [
                            context.t('social_posts.audience_public'),
                            context.t('social_posts.audience_friends'),
                            context.t('social_posts.audience_private'),
                          ],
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
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            context.t('social_posts.audience_friends_hint'),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm + 4),

                // ── Titre ──────────────────────────────────────────────────
                TextFormField(
                  controller: _titleCtrl,
                  decoration: InputDecoration(
                    labelText: context.t('social_posts.composer_title_label'),
                    filled: true,
                    fillColor: c.subtleSurface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide(color: c.primary, width: 1.5),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm + 4),

                // ── Corps ──────────────────────────────────────────────────
                TextFormField(
                  controller: _bodyCtrl,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: context.t('social_posts.composer_body_label'),
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: c.subtleSurface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide(color: c.primary, width: 1.5),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 3) {
                      return context.tRead(
                        'social_posts.composer_body_min_error',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.sm + 4),

                // ── Actions annexes ────────────────────────────────────────
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(
                        _imageName ??
                            context.t('social_posts.composer_add_image'),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _showAlgoField = !_showAlgoField),
                      icon: const Icon(Icons.code_rounded, size: 18),
                      label: Text(
                        _showAlgoField
                            ? context.t('social_posts.composer_hide_algo')
                            : context.t('social_posts.composer_attach_algo'),
                      ),
                    ),
                  ],
                ),

                // ── Aperçu image ───────────────────────────────────────────
                if (_imageBytes != null) ...[
                  const SizedBox(height: AppSpacing.sm + 4),
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.chip),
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
                        top: AppSpacing.sm,
                        right: AppSpacing.sm,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.icon(
                              onPressed: _editCurrentImage,
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: Text(
                                context.t('social_posts.composer_edit_annotate'),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.black.withValues(
                                  alpha: 0.65,
                                ),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs + 2),
                            IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black.withValues(
                                  alpha: 0.65,
                                ),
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

                // ── Champ algo ─────────────────────────────────────────────
                if (_showAlgoField) ...[
                  const SizedBox(height: AppSpacing.sm + 4),
                  TextFormField(
                    controller: _algoCtrl,
                    maxLines: 4,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      labelText: context.t('social_posts.composer_algo_label'),
                      filled: true,
                      fillColor: c.subtleSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(color: c.primary, width: 1.5),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide.none,
                      ),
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
