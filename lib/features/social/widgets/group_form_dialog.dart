import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/models/social_group.dart';
import '../../../core/services/social_groups_service.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../../../core/widgets/ngenou_ui.dart';

/// Dialogue responsive et épuré pour créer ou modifier un groupe.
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
          'L\'image dépasse 2 Mo. Choisis une image plus légère.',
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
        'Le nom du groupe doit contenir au moins 3 caractères.',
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final existingCover = widget.existing?.coverUrl;
    final hasRemoteLogo =
        !_clearLogo && existingCover != null && existingCover.isNotEmpty;

    return Dialog(
      backgroundColor: ngenouBgColor(isDark),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit
                          ? 'Paramètres du groupe'
                          : 'Créer un groupe',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed:
                        _saving ? null : () => Navigator.pop(context, false),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Logo & Icône compact ─────────────────────────────────────
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: primary.withValues(alpha: 0.14),
                    backgroundImage: _logoBytes != null
                        ? MemoryImage(_logoBytes!)
                        : hasRemoteLogo
                            ? NetworkImage(existingCover) as ImageProvider
                            : null,
                    child: (_logoBytes == null && !hasRemoteLogo)
                        ? Icon(
                            groupIconFromKey(_iconKey),
                            color: primary,
                            size: 26,
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _pickLogo,
                          icon: const Icon(Icons.image_outlined, size: 17),
                          label: Text(
                            _logoName ?? 'Importer un logo',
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
                            child: const Text('Retirer'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kGroupIconOptions.map((opt) {
                    final selected = _iconKey == opt.key;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Tooltip(
                        message: opt.label,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _iconKey = opt.key),
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: selected
                                  ? primary.withValues(alpha: 0.18)
                                  : ngenouCardColor(isDark),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? primary
                                    : ngenouBorderColor(isDark),
                              ),
                            ),
                            child: Icon(
                              opt.icon,
                              size: 18,
                              color: selected
                                  ? primary
                                  : (isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),

              // ── Champs principaux ────────────────────────────────────────
              TextField(
                controller: _nameCtrl,
                decoration: ngenouInputDecoration(
                  context,
                  labelText: 'Nom du groupe',
                  hintText: 'Ex: Club Algorithme, Projet L3...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: ngenouInputDecoration(
                  context,
                  labelText: 'Description',
                  hintText: 'Objectif du groupe en quelques mots',
                ),
              ),
              const SizedBox(height: 12),

              if (!_isEdit) ...[
                DropdownButtonFormField<GroupCategory>(
                  initialValue: _category,
                  decoration: ngenouInputDecoration(
                    context,
                    labelText: 'Catégorie',
                  ),
                  items: GroupCategory.values
                      .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _category = v;
                        if (v == GroupCategory.project && _iconKey == 'groups') {
                          _iconKey = 'rocket';
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],

              LayoutBuilder(
                builder: (ctx, c) {
                  final visField = DropdownButtonFormField<GroupVisibility>(
                    initialValue: _visibility,
                    decoration: ngenouInputDecoration(
                      context,
                      labelText: 'Confidentialité',
                    ),
                    items: GroupVisibility.values
                        .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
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
                    decoration: ngenouInputDecoration(
                      context,
                      labelText: 'Adhésion',
                    ),
                    items: GroupJoinPolicy.values
                        .where(
                          (j) =>
                              _visibility == GroupVisibility.public ||
                              j != GroupJoinPolicy.open,
                        )
                        .map((j) => DropdownMenuItem(value: j, child: Text(j.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _joinPolicy = v);
                    },
                  );

                  if (c.maxWidth < 380) {
                    return Column(
                      children: [
                        visField,
                        const SizedBox(height: 12),
                        joinField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: visField),
                      const SizedBox(width: 10),
                      Expanded(child: joinField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _rulesCtrl,
                maxLines: 2,
                decoration: ngenouInputDecoration(
                  context,
                  labelText: 'Règles du groupe (optionnel)',
                ),
              ),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _saving ? null : () => Navigator.pop(context, false),
                    child: const Text('Annuler'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isEdit ? 'Enregistrer' : 'Créer le groupe'),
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
