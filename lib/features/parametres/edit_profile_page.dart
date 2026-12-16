import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

enum ProfileCategory { eleve, etudiant, enseignant }

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _subjectsController = TextEditingController();
  final _motivationController = TextEditingController();
  final _bioController = TextEditingController();

  ProfileCategory _category = ProfileCategory.eleve;
  String _eleveLevel = 'secondaire'; // 'primaire' ou 'secondaire'
  bool _isVerifiedTeacher = false;
  Map<String, dynamic>? _latestTeacherRequest;
  Uint8List? _docBytes;
  String? _docName;
  Uint8List? _avatarBytes;
  String? _avatarFileName;
  String? _currentAvatarUrl;
  Set<String> _selectedInterests = {};
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _subjectsController.dispose();
    _motivationController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentProfile() async {
    final name = await AuthService.getUsername();
    final role = await AuthService.getUserRole();
    final level = await AuthService.getSchoolLevel() ?? 'secondaire';
    final contact = await AuthService.getContactIdentifier();
    final publicFields = await SocialProfileService.getMyPublicFields();
    final latestReq = (role == 'teacher' || role == 'admin')
        ? null
        : await AuthService.getLatestTeacherRequest();

    if (mounted) {
      final rawInterests = publicFields['interests'];
      setState(() {
        _nameController.text = name == 'Ami' ? '' : name;
        _contactController.text = contact ?? '';
        _bioController.text = (publicFields['bio'] as String?) ?? '';
        final dbAvatar = publicFields['avatar_url'] as String?;
        _currentAvatarUrl = (dbAvatar != null && dbAvatar.trim().isNotEmpty)
            ? dbAvatar.trim()
            : AuthService.googleAvatarUrl;
        _selectedInterests = rawInterests is List
            ? rawInterests.map((e) => e.toString()).toSet()
            : <String>{};
        _isVerifiedTeacher = role == 'teacher' || role == 'admin';
        _latestTeacherRequest = latestReq;

        if (_isVerifiedTeacher) {
          _category = ProfileCategory.enseignant;
        } else if (level == 'superieur') {
          _category = ProfileCategory.etudiant;
        } else {
          _category = ProfileCategory.eleve;
          _eleveLevel = level == 'primaire' ? 'primaire' : 'secondaire';
        }

        _isLoading = false;
      });
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final newName = _nameController.text.trim();
      final newContact = _contactController.text.trim();

      // Sauvegarde du nom
      if (newName.isNotEmpty) {
        await AuthService.updateUsername(newName);
      }

      // Sauvegarde du contact
      if (newContact.isNotEmpty) {
        await AuthService.updateContact(newContact);
      }

      // Sauvegarde bio, centres d'intérêt & avatar public
      if (AuthService.isAuthenticated) {
        await SocialProfileService.updateMyPublicFields(
          bio: _bioController.text,
          interests: _selectedInterests.toList(),
          avatarBytes: _avatarBytes,
          avatarFileName: _avatarFileName,
        );
      }

      // Sauvegarde du rôle / demande enseignant et niveau scolaire
      String successMessage = 'Profil mis à jour avec succès !';
      if (_category == ProfileCategory.enseignant) {
        if (!_isVerifiedTeacher) {
          final status = _latestTeacherRequest?['status'] as String?;
          if (status != 'pending') {
            await AuthService.submitTeacherRequest(
              motivation: _motivationController.text,
              subjectAreas: _subjectsController.text,
              documentBytes: _docBytes,
              documentName: _docName,
            );
            successMessage =
                'Profil enregistré et demande enseignant envoyée pour validation !';
          }
        }
      } else if (_category == ProfileCategory.etudiant) {
        if (!_isVerifiedTeacher) {
          await AuthService.updateUserRole('student');
        }
        await AuthService.updateSchoolLevel('superieur');
      } else {
        if (!_isVerifiedTeacher) {
          await AuthService.updateUserRole('student');
        }
        await AuthService.updateSchoolLevel(_eleveLevel);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: context.colors.success,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text('Éditer mon profil', style: context.text.titleLarge),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: c.background,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: c.primary))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppBreakpoints.feedMaxWidth,
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.isDesktop
                        ? AppSpacing.lg
                        : AppSpacing.md,
                    vertical: 20,
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ─── Avatar cliquable ──────────────────────────────────
                        Center(
                          child: GestureDetector(
                            onTap: _pickAvatar,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                UserAvatar(
                                  name: _nameController.text,
                                  avatarUrl: _currentAvatarUrl,
                                  imageBytes: _avatarBytes,
                                  radius: 44,
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: c.cardSurface,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: c.border,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.camera_alt_rounded,
                                      size: 16,
                                      color: c.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Center(
                          child: Text(
                            'Appuie sur l\'avatar pour changer de photo (max 2 Mo)',
                            style: context.text.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 22),

                        // ─── 1. Nom d'utilisateur ──────────────────────────────
                        _fieldLabel(context, 'Nom d\'utilisateur'),
                        AppTextFormField(
                          controller: _nameController,
                          hintText: 'Entrez votre nom ou pseudo',
                          prefixIcon: Icons.person_outline_rounded,
                          textCapitalization: TextCapitalization.words,
                          onChanged: (_) => setState(() {}),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Veuillez saisir votre nom';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),

                        // ─── 2. Numéro de téléphone ou Email ────────────────────
                        _fieldLabel(
                          context,
                          'Numéro de téléphone ou E-mail',
                        ),
                        AppTextFormField(
                          controller: _contactController,
                          keyboardType: TextInputType.emailAddress,
                          hintText:
                              '+237 6XX XX XX XX ou email@exemple.com',
                          prefixIcon: Icons.contact_phone_outlined,
                        ),
                        const SizedBox(height: 20),

                        // ─── Bio publique ──────────────────────────────────────
                        _fieldLabel(context, 'Bio publique'),
                        AppTextFormField(
                          controller: _bioController,
                          maxLines: 3,
                          maxLength: 240,
                          textCapitalization: TextCapitalization.sentences,
                          hintText:
                              'Présente-toi en quelques mots (objectifs, domaines...) ',
                        ),
                        const SizedBox(height: 16),

                        // ─── Centres d'intérêt ─────────────────────────────────
                        _fieldLabel(context, 'Centres d\'intérêt'),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: SocialProfileService.suggestedInterests.map((
                            topic,
                          ) {
                            final selected = _selectedInterests.contains(topic);
                            return AppChip(
                              label: topic,
                              selected: selected,
                              onTap: () {
                                setState(() {
                                  if (selected) {
                                    _selectedInterests.remove(topic);
                                  } else {
                                    _selectedInterests.add(topic);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),

                        // ─── 3. Choix du profil ────────────────────────────────
                        _fieldLabel(context, 'Statut & Profil'),
                        const SizedBox(height: AppSpacing.xs),
                        _profileOptionTile(
                          context,
                          category: ProfileCategory.eleve,
                          title: 'Élève',
                          subtitle:
                              'Collège, Lycée ou Primaire (6e à Terminale)',
                          icon: Icons.backpack_rounded,
                          color: c.info,
                        ),
                        const SizedBox(height: 10),
                        _profileOptionTile(
                          context,
                          category: ProfileCategory.etudiant,
                          title: 'Étudiant',
                          subtitle:
                              'Études supérieures, Université ou Grandes écoles',
                          icon: Icons.school_rounded,
                          color: c.success,
                        ),
                        const SizedBox(height: 10),
                        _profileOptionTile(
                          context,
                          category: ProfileCategory.enseignant,
                          title: _isVerifiedTeacher
                              ? 'Enseignant (Vérifié)'
                              : 'Enseignant',
                          subtitle: _isVerifiedTeacher
                              ? 'Statut enseignant actif'
                              : 'Créateur de cours (validation administrateur requise)',
                          icon: Icons.co_present_rounded,
                          color: c.warning,
                        ),

                        // ─── Demande de statut enseignant ──────────────────────
                        if (_category == ProfileCategory.enseignant &&
                            !_isVerifiedTeacher) ...[
                          const SizedBox(height: 16),
                          _buildTeacherRequestBox(context),
                        ],

                        // ─── Sous-niveau pour l'élève ──────────────────────────
                        if (_category == ProfileCategory.eleve) ...[
                          const SizedBox(height: 16),
                          Padding(
                            padding: const EdgeInsets.only(
                              left: AppSpacing.xs,
                              bottom: AppSpacing.sm,
                            ),
                            child: Text(
                              'Niveau de l\'élève :',
                              style: context.text.bodyMedium,
                            ),
                          ),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              AppChip(
                                label: 'Primaire',
                                selected: _eleveLevel == 'primaire',
                                onTap: () => setState(
                                  () => _eleveLevel = 'primaire',
                                ),
                              ),
                              AppChip(
                                label: 'Secondaire (6e - Tle)',
                                selected: _eleveLevel == 'secondaire',
                                onTap: () => setState(
                                  () => _eleveLevel = 'secondaire',
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 36),

                        // ─── Bouton Enregistrer ────────────────────────────────
                        AppButton(
                          label: _isSaving
                              ? 'Enregistrement...'
                              : 'Enregistrer les modifications',
                          icon: Icons.check_rounded,
                          loading: _isSaving,
                          fullWidth: true,
                          onPressed: _isSaving ? null : _saveProfile,
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _fieldLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        bottom: AppSpacing.sm,
      ),
      child: Text(label, style: context.text.titleSmall),
    );
  }

  Widget _profileOptionTile(
    BuildContext context, {
    required ProfileCategory category,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final c = context.colors;
    final isSelected = _category == category;

    return AppCard(
      padding: EdgeInsets.zero,
      highlightColor: isSelected ? c.primary : null,
      onTap: () => setState(() => _category = category),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  const SizedBox(height: 2),
                  Text(subtitle, style: context.text.bodySmall),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected ? c.primary : c.textDisabled,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAvatar() async {
    final c = context.colors;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;

      if (bytes.lengthInBytes > 2 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('L\'avatar ne doit pas dépasser 2 Mo.'),
              backgroundColor: c.error,
            ),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _avatarBytes = bytes;
          _avatarFileName = file.name;
        });
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _pickTeacherDocument() async {
    final c = context.colors;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Impossible de lire le fichier sélectionné.'),
              backgroundColor: c.error,
            ),
          );
        }
        return;
      }

      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Le fichier dépasse la limite de 5 Mo.'),
              backgroundColor: c.error,
            ),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _docBytes = bytes;
          _docName = file.name;
        });
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Widget _buildTeacherRequestBox(BuildContext context) {
    final c = context.colors;
    final status = _latestTeacherRequest?['status'] as String?;

    if (status == 'pending') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.warning.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          border: Border.all(color: c.warning.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.hourglass_top_rounded, color: c.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Votre demande de statut enseignant est en cours de validation par un administrateur.',
                style: context.text.bodyMedium?.copyWith(
                  color: c.textPrimary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      highlightColor: c.warning,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            status == 'rejected'
                ? 'Demande précédente refusée — vous pouvez soumettre une nouvelle demande :'
                : 'Demande de validation enseignant',
            style: context.text.titleSmall,
          ),
          const SizedBox(height: 10),
          AppTextFormField(
            controller: _subjectsController,
            labelText: 'Matières enseignées (optionnel)',
            hintText: 'Ex: Mathématiques, Physique, Algorithmique',
          ),
          const SizedBox(height: 10),
          AppTextFormField(
            controller: _motivationController,
            maxLines: 2,
            labelText: 'Présentation / justificatif',
            hintText: 'Établissement, expérience ou cours souhaités...',
            validator: (val) {
              if (_category == ProfileCategory.enseignant &&
                  !_isVerifiedTeacher &&
                  (val == null || val.trim().length < 10)) {
                return 'Veuillez décrire brièvement votre parcours (min. 10 caractères)';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: _docName == null
                      ? 'Joindre un diplôme / justificatif (Image ou PDF)'
                      : _docName!,
                  icon: Icons.upload_file_rounded,
                  variant: AppButtonVariant.outlined,
                  onPressed: _pickTeacherDocument,
                ),
              ),
              if (_docName != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Retirer le fichier',
                  onPressed: () => setState(() {
                    _docBytes = null;
                    _docName = null;
                  }),
                  icon: Icon(Icons.close_rounded, size: 18, color: c.error),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Optionnel mais recommandé pour accélérer la vérification (max 5 Mo, JPG/PNG/PDF).',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
