import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/language_switcher.dart';

/// Largeur maximale du formulaire sur desktop.
const double _kFormMaxWidth = 440.0;

/// Formatter qui limite le nombre de chiffres saisis (ignore les non-chiffres
/// déjà présents comme le + ou les espaces du préfixe).
class _PhoneDigitsFormatter extends TextInputFormatter {
  final int maxDigits;
  const _PhoneDigitsFormatter({required this.maxDigits});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > maxDigits) return oldValue;
    return newValue;
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _isPhoneMode = true;
  bool _isLoading = false;
  bool _showPassword = false;
  String? _errorMessage;
  String _selectedRole = 'student'; // 'student' ou 'teacher'
  String _selectedLevel = 'secondaire'; // 'primaire', 'secondaire', 'superieur'

  @override
  void initState() {
    super.initState();
    // Nettoie silencieusement l'ancien flag de réinitialisation sans afficher de bandeau.
    AuthService.consumeAppResetNotice();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _performSyncAndRedirect(
    BuildContext context,
    String successMsg,
  ) async {
    if (mounted) setState(() => _isLoading = false);
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final successColor = context.colors.success;
    final blocked = AppFlowService.overlaysBlockingNotifier.value;
    context.go('/');
    if (!blocked) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(successMsg),
          backgroundColor: successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final connectivity = Provider.of<ConnectivityService>(
      context,
      listen: false,
    );
    if (!connectivity.hasConnection) {
      await connectivity.recheck();
      if (!connectivity.hasConnection) {
        setState(
          () => _errorMessage = context.tRead('auth.err_network_short'),
        );
        return;
      }
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      if (_isPhoneMode) {
        final phone = _phoneController.text.trim();
        final password = _passwordController.text;
        if (_isSignUp) {
          await AuthService.signUpWithPhone(
            phone: phone,
            password: password,
            username: _usernameController.text.trim(),
            role: _selectedRole,
            schoolLevel: _selectedRole == 'student' ? _selectedLevel : null,
          );
        } else {
          await AuthService.signInWithPhone(phone: phone, password: password);
        }
      } else {
        final email = _emailController.text.trim();
        final password = _passwordController.text;
        if (_isSignUp) {
          final res = await AuthService.signUpWithEmail(
            email: email,
            password: password,
            username: _usernameController.text.trim(),
            role: _selectedRole,
            schoolLevel: _selectedRole == 'student' ? _selectedLevel : null,
          );
          // Si la connexion directe après inscription a échoué (email_not_confirmed),
          // on informe l'utilisateur de confirmer son email
          if (res.session == null) {
            if (mounted) {
              setState(() {
                _isLoading = false;
                _isSignUp = false;
                _errorMessage =
                    "Votre compte a été créé ! Confirmez votre adresse e-mail ($email) "
                    "puis connectez-vous avec vos identifiants.";
              });
            }
            return;
          }
        } else {
          await AuthService.signInWithEmail(email: email, password: password);
        }
      }
      if (mounted) {
        await _performSyncAndRedirect(
          context,
          _isSignUp
              ? context.tRead('auth.signup_success')
              : context.tRead('auth.signin_success'),
        );
      }
    } catch (e) {
      debugPrint("Auth error: $e");
      setState(() => _errorMessage = _friendlyAuthError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showEmailConfirmationDialog(String email) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        bool isResending = false;
        bool resent = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            final dialogColors = context.colors;
            return AlertDialog(
              backgroundColor: dialogColors.cardSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              title: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: dialogColors.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.mark_email_unread_outlined,
                      color: dialogColors.primary,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    "Vérifiez votre boîte e-mail",
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Un e-mail de confirmation a été envoyé à :",
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: dialogColors.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      email,
                      style: context.text.labelLarge?.copyWith(
                        color: dialogColors.primary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    context.tRead('auth.email_confirmation_body'),
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall,
                  ),
                  if (resent) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: dialogColors.success.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.check_circle_outline_rounded,
                            color: dialogColors.success,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.tRead('auth.email_resent_success'),
                            style: context.text.bodySmall?.copyWith(
                              color: dialogColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              actionsAlignment: MainAxisAlignment.spaceBetween,
              actions: [
                TextButton(
                  onPressed: isResending || resent
                      ? null
                      : () async {
                          setDialogState(() => isResending = true);
                          try {
                            await AuthService.resendVerificationEmail(email);
                            if (context.mounted) {
                              setDialogState(() {
                                isResending = false;
                                resent = true;
                              });
                            }
                          } catch (e) {
                            if (context.mounted) {
                              setDialogState(() => isResending = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    _friendlyAuthError(e.toString()),
                                  ),
                                  backgroundColor: context.colors.error,
                                ),
                              );
                            }
                          }
                        },
                  child: isResending
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          context.tRead('auth.resend_email'),
                          style: context.text.labelSmall,
                        ),
                ),
                AppButton(
                  label: context.tRead('auth.understood'),
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showForgotPasswordDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => _ForgotPasswordDialog(
        initialEmail: !_isPhoneMode ? _emailController.text.trim() : '',
        isPhoneMode: _isPhoneMode,
        onPasswordResetSuccess: (ctx, msg) async {
          if (mounted) {
            await _performSyncAndRedirect(context, msg);
          }
        },
      ),
    );
  }

  String _friendlyAuthError(String raw) {
    final msg = raw.toLowerCase();
    if (msg.contains('user already registered') ||
        msg.contains('already registered')) {
      return AppL10n.tr('auth.err_already_registered');
    }
    if (msg.contains('invalid login credentials') ||
        msg.contains('invalid_credentials')) {
      return AppL10n.tr('auth.err_invalid_login');
    }
    if (msg.contains('email not confirmed') ||
        msg.contains('email_not_confirmed')) {
      return AppL10n.tr('auth.err_email_unconfirmed');
    }
    if (msg.contains('password should be at least') ||
        msg.contains('weak_password')) {
      return AppL10n.tr('auth.err_weak_password');
    }
    if (msg.contains('network') ||
        msg.contains('socket') ||
        msg.contains('connection') ||
        msg.contains('timeout') ||
        msg.contains('unreachable')) {
      return AppL10n.tr('auth.err_network');
    }
    if (msg.contains('too many requests') || msg.contains('rate_limit')) {
      return AppL10n.tr('auth.err_rate_limit');
    }
    if (msg.contains('user not found') || msg.contains('no user')) {
      return AppL10n.tr('auth.err_user_not_found');
    }
    if (msg.contains('phone') && msg.contains('invalid')) {
      return AppL10n.tr('auth.err_phone_invalid');
    }
    if (msg.contains('profiles_school_level_check')) {
      return AppL10n.tr('auth.err_school_level');
    }
    return raw
        .replaceAll("Exception:", "")
        .replaceAll("AuthException:", "")
        .trim();
  }

  Future<void> _handleGoogleSignIn() async {
    final connectivity = Provider.of<ConnectivityService>(
      context,
      listen: false,
    );
    if (!connectivity.hasConnection) {
      await connectivity.recheck();
      if (!connectivity.hasConnection) {
        setState(
          () => _errorMessage = context.tRead('auth.err_network_short'),
        );
        return;
      }
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final success = await AuthService.signInWithGoogle();
      if (success) {
        if (mounted) {
          await _performSyncAndRedirect(
            context,
            context.tRead('auth.signin_success'),
          );
        }
      } else {
        setState(
          () => _errorMessage = "Connexion Google Échouée, veuillez réessayer.",
        );
      }
    } catch (e) {
      debugPrint("Google Sign-In error: $e");
      String message = _friendlyAuthError(e.toString());
      if (e.toString().contains("ApiException: 10") ||
          e.toString().contains("DEVELOPER_ERROR")) {
        message = "Erreur de configuration Google. Contactez le support.";
      }
      setState(() => _errorMessage = message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = context.isDesktop;
    final isTablet = context.screenWidth >= 600;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: c.background,
        body: Stack(
          children: [
            _buildBackground(isDark),

            if (Navigator.of(context).canPop())
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: AppSpacing.sm,
                    top: AppSpacing.sm,
                  ),
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: c.textPrimary,
                      size: 20,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: c.subtleSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                      ),
                    ),
                  ),
                ),
              ),

            if (isDesktop)
              _buildDesktopLayout(isDark)
            else
              _buildMobileTabletLayout(isDark, isTablet),

            // ── Toggle langue & thème en haut à droite ──
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(
                    right: AppSpacing.sm,
                    top: AppSpacing.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LanguagePillSwitcher(),
                      const SizedBox(width: AppSpacing.xs),
                      _buildDarkModeToggle(isDark),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Layout PC : deux colonnes ──────────────────────────────────────────────
  Widget _buildDesktopLayout(bool isDark) {
    final c = context.colors;
    final media = MediaQuery.of(context);

    return SafeArea(
      child: Row(
        children: [
          // Colonne gauche — branding & aperçu de la valeur
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl * 1.25,
                vertical: AppSpacing.xl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: media.size.height -
                      media.padding.top -
                      media.padding.bottom -
                      AppSpacing.xl * 2,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 108,
                              height: 108,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.cardSurface,
                                border: Border.all(
                                  color: c.primary.withValues(
                                    alpha: isDark ? 0.35 : 0.22,
                                  ),
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: c.primary.withValues(
                                      alpha: isDark ? 0.22 : 0.12,
                                    ),
                                    blurRadius: 28,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/images/logo.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Ngenou',
                                    style: context.text.headlineMedium
                                        ?.copyWith(
                                          fontSize: 34,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.4,
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    context.t('auth.tagline'),
                                    style: context.text.bodyMedium?.copyWith(
                                      color: c.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        _desktopFeatureCard(
                          icon: Icons.folder_copy_rounded,
                          accent: c.primary,
                          title: context.t('auth.desktop_feat1_title'),
                          subtitle: context.t('auth.desktop_feat1_sub'),
                        ),
                        const SizedBox(height: 12),
                        _desktopFeatureCard(
                          icon: Icons.groups_rounded,
                          accent: c.success,
                          title: context.t('auth.desktop_feat2_title'),
                          subtitle: context.t('auth.desktop_feat2_sub'),
                        ),
                        const SizedBox(height: 12),
                        _desktopFeatureCard(
                          icon: Icons.auto_awesome_rounded,
                          accent: c.info,
                          title: context.t('auth.desktop_feat3_title'),
                          subtitle: context.t('auth.desktop_feat3_sub'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Divider vertical
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            color: c.divider,
          ),
          // Colonne droite — formulaire (sans header, déjà dans la colonne gauche)
          Expanded(
            flex: 5,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.lg,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _kFormMaxWidth),
                  child: _buildFormContent(isDark, showHeader: false),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopFeatureCard({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
  }) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.cardSurface.withValues(alpha: isDark ? 0.86 : 0.92),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Layout Mobile / Tablette ───────────────────────────────────────────────
  Widget _buildMobileTabletLayout(bool isDark, bool isTablet) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: isTablet ? AppSpacing.xl : AppSpacing.md,
            vertical: AppSpacing.lg,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isTablet ? 480 : double.infinity,
            ),
            child: _buildFormContent(isDark),
          ),
        ),
      ),
    );
  }

  // ── Contenu du formulaire (partagé) ───────────────────────────────────────
  Widget _buildFormContent(bool isDark, {bool showHeader = true}) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader) ...[
            _buildHeader(isDark),
            const SizedBox(height: 20),
          ],
          // Card principale qui regroupe tout
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAuthActionSwitcher(isDark),
                const SizedBox(height: 18),
                if (_isSignUp) ...[
                  _buildRoleSelector(),
                  const SizedBox(height: 20),
                ],
                _buildModeSelector(isDark),
                const SizedBox(height: 20),
                _buildFormFields(),
                const SizedBox(height: 20),
                _buildSubmitButton(),
                const SizedBox(height: 20),
                _buildDivider(),
                const SizedBox(height: 20),
                _buildGoogleButton(),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildToggleLink(),
          const SizedBox(height: AppSpacing.sm),
          _buildFooterText(),
        ],
      ),
    );
  }

  // ── Champs du formulaire ───────────────────────────────────────────────────
  Widget _buildFormFields() {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isSignUp) ...[
          _buildFieldLabel(
            context.t('auth.username_label'),
          ),
          const SizedBox(height: 6),
          AppTextFormField(
            controller: _usernameController,
            hintText: context.t('auth.username_hint'),
            prefixIcon: Icons.person_rounded,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? context.tRead('common.required_field')
                : null,
          ),
          const SizedBox(height: 18),
        ],
        _buildFieldLabel(
          _isPhoneMode
              ? context.t('auth.phone_label')
              : context.t('auth.email_label'),
        ),
        const SizedBox(height: 6),
        if (_isPhoneMode)
          AppTextFormField(
            controller: _phoneController,
            hintText: "+237 6XX XX XX XX",
            prefixIcon: Icons.phone_rounded,
            keyboardType: TextInputType.phone,
            inputFormatters: const [_PhoneDigitsFormatter(maxDigits: 17)],
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('common.required_field');
              }
              final digits = v.trim().replaceAll(RegExp(r'\D'), '');
              if (digits.length < 7 || digits.length > 17) {
                return context.tRead('auth.phone_digits_range');
              }
              return null;
            },
          )
        else
          AppTextFormField(
            controller: _emailController,
            hintText: "exemple@email.com",
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('common.required_field');
              }
              if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(v)) {
                return context.tRead('auth.invalid_email');
              }
              return null;
            },
          ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildFieldLabel(context.t('auth.password_label')),
            if (!_isSignUp)
              TextButton(
                onPressed: _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: c.textSecondary,
                ),
                child: Text(
                  context.t('auth.forgot_password'),
                  style: context.text.labelSmall,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        AppTextFormField(
          controller: _passwordController,
          hintText: "••••••••••",
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: !_showPassword,
          suffixIcon: IconButton(
            icon: Icon(
              _showPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 20,
              color: c.textSecondary,
            ),
            onPressed: () => setState(() => _showPassword = !_showPassword),
          ),
          validator: (v) {
            if (v == null || v.isEmpty) {
              return context.tRead('common.required_field');
            }
            if (v.length < 6) {
              return context.tRead('auth.password_min');
            }
            return null;
          },
        ),
        if (_isSignUp && _selectedRole == 'student') ...[
          const SizedBox(height: 18),
          _buildSchoolLevelSelector(),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: c.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: c.error.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: c.error,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: context.text.bodySmall?.copyWith(
                          color: c.error,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_errorMessage!.contains('Confirmez votre adresse') &&
                    !_isPhoneMode &&
                    _emailController.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: c.error,
                      ),
                      onPressed: () => _showEmailConfirmationDialog(
                        _emailController.text.trim(),
                      ),
                      icon: Icon(
                        Icons.mark_email_unread_outlined,
                        size: 14,
                        color: c.error,
                      ),
                      label: Text(
                        "Renvoyer le lien de confirmation",
                        style: context.text.labelSmall?.copyWith(
                          color: c.error,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: context.text.labelSmall?.copyWith(letterSpacing: 0.8),
    );
  }

  Widget _buildFooterText() {
    return Text(
      context.t('auth.footer_terms'),
      textAlign: TextAlign.center,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.textDisabled,
      ),
    );
  }

  Widget _buildBackground(bool isDark) {
    final c = context.colors;

    if (isDark) {
      return Stack(
        children: [
          Container(color: c.background),
          // Aura en haut à droite
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c.primary.withValues(alpha: 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Aura en bas à gauche
          Positioned(
            bottom: -60,
            left: -40,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c.info.withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
              child: const SizedBox.shrink(),
            ),
          ),
        ],
      );
    }

    // Mode clair : dégradé doux + halos lumineux discrets
    return Stack(
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                c.primary.withValues(alpha: 0.08),
                c.background,
                c.background,
              ],
              stops: const [0.0, 0.42, 1.0],
            ),
          ),
        ),
        Positioned(
          top: -90,
          right: -70,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  c.primary.withValues(alpha: 0.12),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -80,
          left: -60,
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  c.info.withValues(alpha: 0.09),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(bool isDark) {
    final c = context.colors;

    return Column(
      children: [
        // Logo avec halo coloré raffiné (plus compact pour garder le formulaire visible)
        Container(
          width: 104,
          height: 104,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.cardSurface,
            border: Border.all(
              color: c.primary.withValues(alpha: isDark ? 0.34 : 0.22),
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: c.primary.withValues(alpha: isDark ? 0.24 : 0.12),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
        ),
        const SizedBox(height: 14),
        Text(
          _isSignUp
              ? context.t('auth.create_account_title')
              : context.t('auth.welcome_back'),
          textAlign: TextAlign.center,
          style: context.text.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _isSignUp
              ? context.t('auth.signup_subtitle')
              : context.t('auth.login_subtitle'),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _valuePill(
              Icons.offline_bolt_rounded,
              context.t('auth.pill_offline_courses'),
            ),
            _valuePill(
              Icons.groups_rounded,
              context.t('auth.pill_community'),
            ),
            _valuePill(
              Icons.auto_awesome_rounded,
              context.t('auth.pill_ai_tutor'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _valuePill(IconData icon, String label) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthActionSwitcher(bool isDark) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (_isSignUp) {
                  setState(() {
                    _isSignUp = false;
                    _errorMessage = null;
                  });
                }
              },
              child: AnimatedContainer(
                duration: AppDurations.fast,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !_isSignUp ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  context.t('auth.tab_signin'),
                  style: context.text.labelLarge?.copyWith(
                    color: !_isSignUp ? c.onPrimary : c.textSecondary,
                    fontWeight: !_isSignUp ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (!_isSignUp) {
                  setState(() {
                    _isSignUp = true;
                    _errorMessage = null;
                  });
                }
              },
              child: AnimatedContainer(
                duration: AppDurations.fast,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _isSignUp ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  context.t('auth.tab_signup'),
                  style: context.text.labelLarge?.copyWith(
                    color: _isSignUp ? c.onPrimary : c.textSecondary,
                    fontWeight: _isSignUp ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.t('auth.you_are'),
              style: context.text.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _roleCard(
                label: context.t('auth.role_student'),
                icon: Icons.school_rounded,
                selected: _selectedRole == 'student',
                onTap: () => setState(() => _selectedRole = 'student'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _roleCard(
                label: context.t('auth.role_teacher'),
                icon: Icons.person_pin_rounded,
                selected: _selectedRole == 'teacher',
                onTap: () => setState(() => _selectedRole = 'teacher'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _roleCard({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.colors;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.normal,
        padding: const EdgeInsets.symmetric(
          vertical: 14,
          horizontal: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? c.primaryContainer : c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          border: Border.all(
            color: selected ? c.primary : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: selected ? c.primary : c.textSecondary,
              size: 26,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.text.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? c.primary : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSchoolLevelSelector() {
    final levels = [
      {'key': 'primaire', 'label': context.t('auth.level_primary')},
      {'key': 'secondaire', 'label': context.t('auth.level_secondary')},
      {'key': 'superieur', 'label': context.t('auth.level_higher')},
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          context.t('auth.level_label'),
          style: context.text.bodyMedium,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: levels.map((lvl) {
              return AppChip(
                label: lvl['label']!,
                selected: _selectedLevel == lvl['key'],
                onTap: () => setState(() => _selectedLevel = lvl['key']!),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildModeSelector(bool isDark) {
    final c = context.colors;

    // Style pill sans bordure bleue — indicateur discret sous le texte actif
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Row(
        children: [
          _modeTab(
            context.t('auth.mode_phone'),
            Icons.phone_rounded,
            _isPhoneMode,
            isDark,
            () => setState(() => _isPhoneMode = true),
          ),
          _modeTab(
            context.t('auth.mode_email'),
            Icons.email_outlined,
            !_isPhoneMode,
            isDark,
            () => setState(() => _isPhoneMode = false),
          ),
        ],
      ),
    );
  }

  Widget _modeTab(
    String label,
    IconData icon,
    bool selected,
    bool isDark,
    VoidCallback onTap,
  ) {
    final c = context.colors;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          decoration: BoxDecoration(
            color: selected ? c.cardSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            // Ombre légère uniquement en mode clair pour l'effet "pill soulevé"
            boxShadow: selected && !isDark ? AppShadows.cardLight() : null,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? c.primary : c.textDisabled,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.textPrimary : c.textDisabled,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return AppButton(
      label: _isSignUp
          ? context.t('auth.create_my_account')
          : context.t('auth.sign_in'),
      icon: Icons.arrow_forward_rounded,
      loading: _isLoading,
      fullWidth: true,
      onPressed: _isLoading ? null : _submit,
    );
  }

  Widget _buildDivider() {
    final c = context.colors;

    return Row(
      children: [
        Expanded(child: Divider(color: c.divider, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            context.t('common.or'),
            style: context.text.labelSmall?.copyWith(color: c.textDisabled),
          ),
        ),
        Expanded(child: Divider(color: c.divider, thickness: 1)),
      ],
    );
  }

  Widget _buildGoogleButton() {
    final c = context.colors;

    return OutlinedButton(
      onPressed: _isLoading ? null : _handleGoogleSignIn,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        side: BorderSide(color: c.border),
        backgroundColor: c.cardSurface,
        foregroundColor: c.textPrimary,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/images/google G .png',
            height: 28,
            width: 28,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.g_mobiledata_rounded,
              size: 28,
              color: c.error,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            context.t('auth.continue_google'),
            style: context.text.labelLarge?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildDarkModeToggle(bool isDark) {
    final c = context.colors;

    return GestureDetector(
      onTap: () => context.read<ThemeProvider>().toggleTheme(
        isDark ? ThemeMode.light : ThemeMode.dark,
      ),
      child: AnimatedContainer(
        duration: AppDurations.slow,
        width: 64,
        height: 34,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          color: c.subtleSurface,
          border: Border.all(color: c.border),
        ),
        padding: const EdgeInsets.all(3),
        child: Stack(
          children: [
            // Thumb animé
            AnimatedAlign(
              duration: AppDurations.slow,
              curve: Curves.easeInOut,
              alignment: isDark ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.primary,
                  boxShadow: [
                    BoxShadow(
                      color: c.primary.withValues(alpha: 0.45),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: Icon(
                  isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  size: 15,
                  color: c.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleLink() {
    final c = context.colors;

    return TextButton(
      onPressed: () => setState(() {
        _isSignUp = !_isSignUp;
        _errorMessage = null;
      }),
      child: Text.rich(
        TextSpan(
          style: context.text.bodyMedium,
          children: [
            TextSpan(
              text: _isSignUp
                  ? context.t('auth.already_account')
                  : context.t('auth.new_to_ngenou'),
            ),
            TextSpan(
              text: _isSignUp
                  ? context.t('auth.sign_in')
                  : context.t('auth.create_account_link'),
              style: context.text.bodyMedium?.copyWith(
                color: c.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Dialogue en 3 étapes pour la réinitialisation de mot de passe par code e-mail
class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  final bool isPhoneMode;
  final Future<void> Function(BuildContext, String) onPasswordResetSuccess;

  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.isPhoneMode,
    required this.onPasswordResetSuccess,
  });

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  int _currentStep = 0; // 0: email, 1: code OTP, 2: nouveau mot de passe
  late final TextEditingController _emailController;
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  final _formKeyEmail = GlobalKey<FormState>();
  final _formKeyCode = GlobalKey<FormState>();
  final _formKeyPassword = GlobalKey<FormState>();

  bool _isLoading = false;
  String? _errorMessage;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _codeResent = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSendCode() async {
    if (!_formKeyEmail.currentState!.validate()) return;
    final email = _emailController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final success = await AuthService.requestPasswordReset(email);
      if (!success) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = context.tRead('auth.forgot_no_account');
          });
        }
        return;
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _currentStep = 1;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = context.tRead('auth.forgot_send_err', {'error': e.toString()});
        });
      }
    }
  }

  Future<void> _handleVerifyCode() async {
    if (!_formKeyCode.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final code = _codeController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final isValid = await AuthService.verifyPasswordResetCode(
        email: email,
        code: code,
      );
      if (isValid) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _currentStep = 2;
            _errorMessage = null;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = context.tRead('auth.forgot_code_invalid');
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = context.tRead('auth.forgot_verify_err', {'error': e.toString()});
        });
      }
    }
  }

  Future<void> _handleUpdatePassword() async {
    if (!_formKeyPassword.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final code = _codeController.text.trim();
    final newPassword = _passwordController.text;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final success = await AuthService.completePasswordReset(
        email: email,
        code: code,
        newPassword: newPassword,
      );

      if (success && mounted) {
        Navigator.of(context).pop();
        await widget.onPasswordResetSuccess(
          context,
          context.tRead('auth.forgot_reset_success'),
        );
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = context.tRead('auth.forgot_reset_err');
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = context.tRead('auth.forgot_update_err', {'error': e.toString()});
        });
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null) {
      final clean = data.text!.replaceAll(RegExp(r'\s+'), '').trim();
      _codeController.text = clean;
      setState(() {});
    }
  }

  Future<void> _resendCode() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await AuthService.requestPasswordReset(email);
      if (mounted) {
        setState(() {
          _isLoading = false;
          _codeResent = true;
        });
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) setState(() => _codeResent = false);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = context.tRead('auth.forgot_resend_err', {'error': '$e'});
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return AlertDialog(
      backgroundColor: c.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      title: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _currentStep == 0
                  ? Icons.lock_reset_rounded
                  : _currentStep == 1
                  ? Icons.mark_email_read_rounded
                  : Icons.password_rounded,
              color: c.primary,
              size: 32,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _currentStep == 0
                ? context.t('auth.forgot_email_q')
                : _currentStep == 1
                ? context.t('auth.forgot_code_title')
                : context.t('auth.new_password'),
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_currentStep == 0) _buildStepEmail(),
              if (_currentStep == 1) _buildStepCode(),
              if (_currentStep == 2) _buildStepNewPassword(),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: c.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: c.error,
                        size: 18,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: context.text.bodySmall?.copyWith(
                            color: c.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: _buildActions(),
    );
  }

  Widget _buildStepEmail() {
    final c = context.colors;

    return Form(
      key: _formKeyEmail,
      child: Column(
        children: [
          Text(
            context.t('auth.forgot_step_email'),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: 18),
          AppTextFormField(
            controller: _emailController,
            hintText: "votre-email@exemple.com",
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('auth.forgot_email_required');
              }
              if (!RegExp(
                r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
              ).hasMatch(v.trim())) {
                return context.tRead('auth.forgot_email_invalid');
              }
              return null;
            },
          ),
          if (widget.isPhoneMode) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: c.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      context.t('auth.forgot_phone_hint'),
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStepCode() {
    final c = context.colors;

    return Form(
      key: _formKeyCode,
      child: Column(
        children: [
          Text.rich(
            TextSpan(
              style: context.text.bodyMedium,
              children: [
                TextSpan(text: context.t('auth.forgot_code_sent_to')),
                TextSpan(
                  text: _emailController.text.trim(),
                  style: context.text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => setState(() {
              _currentStep = 0;
              _errorMessage = null;
            }),
            icon: const Icon(Icons.edit_outlined, size: 14),
            label: Text(context.t('auth.forgot_change_email'), style: context.text.labelSmall),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: c.primary,
            ),
          ),
          const SizedBox(height: 12),
          AppTextFormField(
            controller: _codeController,
            hintText: "123456",
            textAlign: TextAlign.center,
            maxLength: 8,
            showCounter: false,
            style: context.text.titleLarge?.copyWith(
              color: c.textPrimary,
              letterSpacing: 6,
            ),
            suffixIcon: IconButton(
              tooltip: context.t('auth.forgot_paste_code'),
              icon: Icon(
                Icons.content_paste_rounded,
                color: c.primary,
                size: 20,
              ),
              onPressed: _pasteFromClipboard,
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('auth.forgot_code_required');
              }
              if (v.trim().length < 6) {
                return context.tRead('auth.forgot_code_min');
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(context.t('auth.forgot_not_received'), style: context.text.bodySmall),
              TextButton(
                onPressed: _isLoading ? null : _resendCode,
                child: Text(
                  _codeResent ? context.t('auth.forgot_resent_ok') : context.t('auth.resend'),
                  style: context.text.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: _codeResent ? c.success : c.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepNewPassword() {
    return Form(
      key: _formKeyPassword,
      child: Column(
        children: [
          Text(
            context.t('auth.forgot_step_password'),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextFormField(
            controller: _passwordController,
            hintText: context.t('auth.new_password'),
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: context.colors.textSecondary,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('auth.forgot_enter_password');
              }
              if (v.trim().length < 6) {
                return context.tRead('auth.forgot_password_min_len');
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          AppTextFormField(
            controller: _confirmPasswordController,
            hintText: context.t('auth.confirm_password'),
            prefixIcon: Icons.lock_reset_rounded,
            obscureText: _obscureConfirm,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: context.colors.textSecondary,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return context.tRead('auth.forgot_confirm_required');
              }
              if (v != _passwordController.text) {
                return context.tRead('auth.passwords_mismatch');
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions() {
    return [
      TextButton(
        onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
        child: Text(
          context.t('common.cancel'),
          style: context.text.labelLarge?.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ),
      AppButton(
        loading: _isLoading,
        label: _currentStep == 0
            ? context.t('auth.send_code')
            : _currentStep == 1
            ? context.t('auth.verify_code')
            : context.t('auth.forgot_save_login'),
        onPressed: _isLoading
            ? null
            : () {
                if (_currentStep == 0) {
                  _handleSendCode();
                } else if (_currentStep == 1) {
                  _handleVerifyCode();
                } else {
                  _handleUpdatePassword();
                }
              },
      ),
    ];
  }
}
