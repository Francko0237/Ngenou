import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/social_group.dart';
import '../../../core/services/social_groups_service.dart';
import '../../../core/widgets/ngenou_feedback.dart';

/// Dialogue responsive pour créer ou modifier un groupe.
class GroupFormDialog extends StatefulWidget {
  final SocialGroup? existing;

  const GroupFormDialog({super.key, this.existing});

  static Future<bool?> show(BuildContext context, {SocialGroup? existing}) {
    return showDialog<bool>(
      context: context,
      builder: (_) => GroupFormDialog(existing: existing),
    );
  }

  @override
  State<GroupFormDialog> createState() => _GroupFormDialogState();
}

class _GroupFormDialogState extends State<GroupFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _rulesCtrl;

  late GroupCategory _category;
  late GroupVisibility _visibility;
  late GroupJoinPolicy _joinPolicy;
  late String _iconKey;

  Uint8List? _logoBytes;
  String? _logoName;
  bool _clearLogo = false;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    _nameCtrl = TextEditingController(text: g?.name ?? '');
    _descCtrl = TextEditingController(text: g?.description ?? '');
    _rulesCtrl = TextEditingController(text: g?.rules ?? '');
    _category = g?.category ?? GroupCategory.community;
    _visibility = g?.visibility ?? GroupVisibility.public;
    _joinPolicy = g?.joinPolicy ?? GroupJoinPolicy.open;
    _iconKey = g?.iconKey ?? 'groups';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _rulesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    if (f.bytes == null || f.bytes!.isEmpty) return;
    if (f.bytes!.lengthInBytes > 2 * 1024 * 1024) {
      if (mounted) {
        showUserErrorSnackBar(
          context,
          context.tRead('social_chat.logo_too_large'),
        );
      }
      return;
    }
    setState(() {
      _logoBytes = f.bytes;
      _logoName = f.name;
      _clearLogo = false;
    });
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().length < 3) {
      showUserErrorSnackBar(
        context,
        context.tRead('social_chat.group_name_min_length'),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      String? coverUrl;
      if (_logoBytes != null && _logoName != null) {
        coverUrl = await SocialGroupsService.uploadGroupLogo(
          bytes: _logoBytes!,
          fileName: _logoName!,
        );
      }
      if (_isEdit) {
        await SocialGroupsService.updateGroupInfo(
          groupId: widget.existing!.id,
          name: _nameCtrl.text,
          description: _descCtrl.text,
          rules: _rulesCtrl.text,
          visibility: _visibility,
          joinPolicy: _joinPolicy,
          iconKey: _iconKey,
          coverUrl: coverUrl,
          clearCoverUrl: _clearLogo && coverUrl == null,
        );
      } else {
        await SocialGroupsService.createGroup(
          name: _nameCtrl.text,
          description: _descCtrl.text,
          category: _category,
          visibility: _visibility,
          joinPolicy: _joinPolicy,
          rules: _rulesCtrl.text,
          iconKey: _iconKey,
          coverUrl: coverUrl,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  String _iconLabel(BuildContext context, GroupIconOption opt) {
    return switch (opt.key) {
      'groups' => context.t('social_chat.icon_groups'),
      'rocket' => context.t('social_chat.icon_rocket'),
      'code' => context.t('social_chat.icon_code'),
      'science' => context.t('social_chat.icon_science'),
      'school' => context.t('social_chat.icon_school'),
      'book' => context.t('social_chat.icon_book'),
      'lightbulb' => context.t('social_chat.icon_lightbulb'),
      'calculate' => context.t('social_chat.icon_calculate'),
      'terminal' => context.t('social_chat.icon_terminal'),
      'palette' => context.t('social_chat.icon_palette'),
      _ => opt.label,
    };
  }

  String _categoryLabel(BuildContext context, GroupCategory cat) {
    return switch (cat) {
      GroupCategory.community => context.t('social_chat.cat_community'),
      GroupCategory.project => context.t('social_chat.cat_project'),
    };
  }

  String _visibilityLabel(BuildContext context, GroupVisibility v) {
    return switch (v) {
      GroupVisibility.public => context.t('social_chat.vis_public'),
      GroupVisibility.private => context.t('social_chat.vis_private'),
    };
  }

  String _joinPolicyLabel(BuildContext context, GroupJoinPolicy j) {
    return switch (j) {
      GroupJoinPolicy.open => context.t('social_chat.join_open'),
      GroupJoinPolicy.approval => context.t('social_chat.join_approval'),
      GroupJoinPolicy.inviteOnly => context.t('social_chat.join_invite_only'),
    };
  }

  InputDecoration _fieldDecor(String label, {String? hint}) {
    final c = context.colors;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: c.subtleSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: c.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final existingCover = widget.existing?.coverUrl;
    final hasRemoteLogo =
        !_clearLogo && existingCover != null && existingCover.isNotEmpty;

    return Dialog(
      backgroundColor: c.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg - 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── En-tête ────────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit
                          ? context.t('social_chat.group_settings_title')
                          : context.t('community.create_group'),
                      style: context.text.titleLarge?.copyWith(fontSize: 19),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm + 6),

              // ── Logo + sélecteur d'icône ───────────────────────────────
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _logoBytes != null
                        ? Image.memory(
                            _logoBytes!,
                            fit: BoxFit.cover,
                            width: 52,
                            height: 52,
                          )
                        : hasRemoteLogo
                        ? Image.network(
                            existingCover,
                            fit: BoxFit.cover,
                            width: 52,
                            height: 52,
                          )
                        : Icon(
                            groupIconFromKey(_iconKey),
                            color: c.primary,
                            size: 26,
                          ),
                  ),
                  const SizedBox(width: AppSpacing.sm + 4),
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs + 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _pickLogo,
                          icon: const Icon(Icons.image_outlined, size: 17),
                          label: Text(
                            _logoName ??
                                context.t('social_chat.import_logo_btn'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_logoBytes != null || hasRemoteLogo)
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                                    _logoBytes = null;
                                    _logoName = null;
                                    _clearLogo = true;
                                  }),
                            child: Text(context.t('social_chat.remove_btn')),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm + 2),

              // ── Icônes ─────────────────────────────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kGroupIconOptions.map((opt) {
                    final selected = _iconKey == opt.key;
                    return Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs + 2),
                      child: Tooltip(
                        message: _iconLabel(context, opt),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                          onTap: () => setState(() => _iconKey = opt.key),
                          child: AnimatedContainer(
                            duration: AppDurations.normal,
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: selected
                                  ? c.primaryContainer
                                  : c.subtleSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.chip,
                              ),
                              border: Border.all(
                                color: selected ? c.primary : c.border,
                              ),
                            ),
                            child: Icon(
                              opt.icon,
                              size: 18,
                              color: selected ? c.primary : c.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // ── Champs ─────────────────────────────────────────────────
              TextField(
                controller: _nameCtrl,
                decoration: _fieldDecor(
                  context.t('social_chat.group_name_label'),
                  hint: context.t('social_chat.group_name_hint'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm + 4),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: _fieldDecor(
                  context.t('social_chat.description_label'),
                  hint: context.t('social_chat.description_hint'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm + 4),

              if (!_isEdit) ...[
                DropdownButtonFormField<GroupCategory>(
                  initialValue: _category,
                  decoration: _fieldDecor(
                    context.t('social_chat.category_label'),
                  ),
                  items: GroupCategory.values
                      .map(
                        (cat) => DropdownMenuItem(
                          value: cat,
                          child: Text(_categoryLabel(context, cat)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _category = v;
                        if (v == GroupCategory.project &&
                            _iconKey == 'groups') {
                          _iconKey = 'rocket';
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm + 4),
              ],

              LayoutBuilder(
                builder: (ctx, constraints) {
                  final visField = DropdownButtonFormField<GroupVisibility>(
                    initialValue: _visibility,
                    decoration: _fieldDecor(
                      context.t('social_chat.visibility_label'),
                    ),
                    items: GroupVisibility.values
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(_visibilityLabel(context, v)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _visibility = v;
                          if (v == GroupVisibility.private &&
                              _joinPolicy == GroupJoinPolicy.open) {
                            _joinPolicy = GroupJoinPolicy.inviteOnly;
                          }
                        });
                      }
                    },
                  );
                  final joinField = DropdownButtonFormField<GroupJoinPolicy>(
                    initialValue: _joinPolicy,
                    decoration: _fieldDecor(
                      context.t('social_chat.join_policy_label'),
                    ),
                    items: GroupJoinPolicy.values
                        .where(
                          (j) =>
                              _visibility == GroupVisibility.public ||
                              j != GroupJoinPolicy.open,
                        )
                        .map(
                          (j) => DropdownMenuItem(
                            value: j,
                            child: Text(_joinPolicyLabel(context, j)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _joinPolicy = v);
                    },
                  );

                  if (constraints.maxWidth < 380) {
                    return Column(
                      children: [
                        visField,
                        const SizedBox(height: AppSpacing.sm + 4),
                        joinField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: visField),
                      const SizedBox(width: AppSpacing.sm + 2),
                      Expanded(child: joinField),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm + 4),
              TextField(
                controller: _rulesCtrl,
                maxLines: 2,
                decoration: _fieldDecor(
                  context.t('social_chat.rules_optional_label'),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // ── Actions ────────────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                    child: Text(context.t('common.cancel')),
                  ),
                  const SizedBox(width: AppSpacing.sm + 2),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _isEdit
                                ? context.t('common.save')
                                : context.t('community.create_group'),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
