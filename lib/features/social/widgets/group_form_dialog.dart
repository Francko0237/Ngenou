import 'dart:math' as math;
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/social_group.dart';
import '../../../core/services/social_groups_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/ngenou_feedback.dart';

/// Dialogue moderne et responsive pour créer ou configurer un groupe / projet.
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
    _nameCtrl.addListener(_onPreviewChanged);
  }

  void _onPreviewChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onPreviewChanged);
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

  InputDecoration _fieldDecor(String label, {String? hint, IconData? icon}) {
    final c = context.colors;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon != null ? Icon(icon, size: 19, color: c.textSecondary) : null,
      filled: true,
      fillColor: c.subtleSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: c.primary, width: 1.5),
      ),
    );
  }

  Widget _buildSectionLabel(BuildContext context, String label) {
    return Text(
      label,
      style: context.text.labelLarge?.copyWith(
        fontSize: 12.5,
        color: context.colors.textSecondary,
        letterSpacing: 0.2,
      ),
    );
  }

  Widget _buildSelectablePill({
    required BuildContext context,
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : c.subtleSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(
              color: selected ? c.primary : c.border,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelLarge?.copyWith(
                  fontSize: 12.5,
                  color: selected ? c.primary : c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final existingCover = widget.existing?.coverUrl;
    final hasRemoteLogo =
        !_clearLogo && existingCover != null && existingCover.isNotEmpty;
    final hasAnyLogo = _logoBytes != null || hasRemoteLogo;
    final previewName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : context.t('social_chat.group_preview_placeholder');
    final maxDialogH = math.min(
      760.0,
      MediaQuery.of(context).size.height * 0.88,
    );

    final availablePolicies = GroupJoinPolicy.values
        .where(
          (j) =>
              _visibility == GroupVisibility.public ||
              j != GroupJoinPolicy.open,
        )
        .toList();

    return Dialog(
      backgroundColor: c.cardSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: BorderSide(color: c.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 540, maxHeight: maxDialogH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── En-tête fixe ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Icon(
                      _isEdit ? Icons.tune_rounded : Icons.group_add_rounded,
                      color: c.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _isEdit
                          ? context.t('social_chat.group_settings_title')
                          : context.t('community.create_group'),
                      style: context.text.titleLarge?.copyWith(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    tooltip: context.t('common.close'),
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    icon: Icon(Icons.close_rounded, color: c.textSecondary),
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.divider),

            // ── Contenu scrollable ───────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Aperçu identité sociale en direct ─────────────────
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            c.primary.withValues(alpha: isDark ? 0.16 : 0.08),
                            c.subtleSurface,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: c.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.border),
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
                                        size: 25,
                                      ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      previewName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: _nameCtrl.text.trim().isEmpty
                                            ? c.textSecondary
                                            : c.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${_categoryLabel(context, _category)} • ${_visibilityLabel(context, _visibility)} • ${_joinPolicyLabel(context, _joinPolicy)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        fontSize: 12,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppButton(
                                label: _logoName ??
                                    context.t('social_chat.import_logo_btn'),
                                icon: Icons.image_outlined,
                                variant: AppButtonVariant.tonal,
                                onPressed: _saving ? null : _pickLogo,
                              ),
                              if (hasAnyLogo)
                                AppButton(
                                  label: context.t('social_chat.remove_btn'),
                                  variant: AppButtonVariant.text,
                                  color: c.error,
                                  onPressed: _saving
                                      ? null
                                      : () => setState(() {
                                          _logoBytes = null;
                                          _logoName = null;
                                          _clearLogo = true;
                                        }),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ── Icône du groupe (Wrap : zéro coupure) ─────────────
                    _buildSectionLabel(
                      context,
                      context.t('social_chat.group_icon_section'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kGroupIconOptions.map((opt) {
                        final selected = _iconKey == opt.key;
                        return Tooltip(
                          message: _iconLabel(context, opt),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                            onTap: () => setState(() => _iconKey = opt.key),
                            child: AnimatedContainer(
                              duration: AppDurations.fast,
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: selected
                                    ? c.primaryContainer
                                    : c.subtleSurface,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.chip,
                                ),
                                border: Border.all(
                                  color: selected ? c.primary : c.border,
                                  width: selected ? 1.4 : 1,
                                ),
                              ),
                              child: Icon(
                                opt.icon,
                                size: 19,
                                color: selected ? c.primary : c.textSecondary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    // ── Identité ──────────────────────────────────────────
                    TextField(
                      controller: _nameCtrl,
                      decoration: _fieldDecor(
                        context.t('social_chat.group_name_label'),
                        hint: context.t('social_chat.group_name_hint'),
                        icon: Icons.badge_outlined,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _descCtrl,
                      maxLines: 2,
                      decoration: _fieldDecor(
                        context.t('social_chat.description_label'),
                        hint: context.t('social_chat.description_hint'),
                        icon: Icons.notes_rounded,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── Catégorie (création uniquement) ───────────────────
                    if (!_isEdit) ...[
                      _buildSectionLabel(
                        context,
                        context.t('social_chat.category_label'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: GroupCategory.values.map((cat) {
                          final selected = _category == cat;
                          final isProj = cat == GroupCategory.project;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: isProj ? 0 : 8,
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.button,
                                  ),
                                  onTap: () => setState(() {
                                    _category = cat;
                                    if (isProj && _iconKey == 'groups') {
                                      _iconKey = 'rocket';
                                    }
                                  }),
                                  child: AnimatedContainer(
                                    duration: AppDurations.fast,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? c.primaryContainer
                                          : c.subtleSurface,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.card - 4,
                                      ),
                                      border: Border.all(
                                        color: selected ? c.primary : c.border,
                                        width: selected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: selected
                                                    ? c.primary.withValues(
                                                        alpha: 0.16,
                                                      )
                                                    : c.cardSurface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadius.chip - 2,
                                                    ),
                                                border: Border.all(
                                                  color: selected
                                                      ? c.primary.withValues(
                                                          alpha: 0.3,
                                                        )
                                                      : c.border,
                                                ),
                                              ),
                                              child: Icon(
                                                isProj
                                                    ? Icons
                                                          .rocket_launch_rounded
                                                    : Icons.groups_rounded,
                                                size: 18,
                                                color: selected
                                                    ? c.primary
                                                    : c.textSecondary,
                                              ),
                                            ),
                                            const Spacer(),
                                            if (selected)
                                              Icon(
                                                Icons.check_circle_rounded,
                                                size: 17,
                                                color: c.primary,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _categoryLabel(context, cat),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.labelLarge
                                              ?.copyWith(
                                                color: selected
                                                    ? c.primary
                                                    : c.textPrimary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          context.t(
                                            isProj
                                                ? 'social_chat.cat_project_sub'
                                                : 'social_chat.cat_community_sub',
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.bodySmall
                                              ?.copyWith(
                                                fontSize: 11,
                                                color: c.textSecondary,
                                                height: 1.25,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── Confidentialité ───────────────────────────────────
                    _buildSectionLabel(
                      context,
                      context.t('social_chat.visibility_label'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: GroupVisibility.values.map((v) {
                        return _buildSelectablePill(
                          context: context,
                          selected: _visibility == v,
                          icon: v == GroupVisibility.public
                              ? Icons.public_rounded
                              : Icons.lock_outline_rounded,
                          label: _visibilityLabel(context, v),
                          onTap: () => setState(() {
                            _visibility = v;
                            if (v == GroupVisibility.private &&
                                _joinPolicy == GroupJoinPolicy.open) {
                              _joinPolicy = GroupJoinPolicy.inviteOnly;
                            }
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // ── Adhésion ──────────────────────────────────────────
                    _buildSectionLabel(
                      context,
                      context.t('social_chat.join_policy_label'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: availablePolicies.map((j) {
                        final icon = switch (j) {
                          GroupJoinPolicy.open => Icons.door_front_door_outlined,
                          GroupJoinPolicy.approval =>
                            Icons.verified_user_outlined,
                          GroupJoinPolicy.inviteOnly =>
                            Icons.mail_outline_rounded,
                        };
                        return _buildSelectablePill(
                          context: context,
                          selected: _joinPolicy == j,
                          icon: icon,
                          label: _joinPolicyLabel(context, j),
                          onTap: () => setState(() => _joinPolicy = j),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // ── Règles du groupe ──────────────────────────────────
                    TextField(
                      controller: _rulesCtrl,
                      maxLines: 4,
                      minLines: 3,
                      decoration: _fieldDecor(
                        context.t('social_chat.rules_optional_label'),
                        icon: Icons.shield_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Pied de page fixe ────────────────────────────────────────
            Divider(height: 1, color: c.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: context.t('common.cancel'),
                    variant: AppButtonVariant.text,
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: _isEdit
                        ? context.t('common.save')
                        : context.t('community.create_group'),
                    icon: _isEdit ? Icons.check_rounded : Icons.add_rounded,
                    loading: _saving,
                    onPressed: _saving ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
