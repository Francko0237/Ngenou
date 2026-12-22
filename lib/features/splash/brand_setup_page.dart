import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/schedule_notification_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';

const _kBrandSetupDone = 'battery_brand_setup_done';
String _userPromptedKey() =>
    'brand_setup_prompted_${AuthService.currentUser?.id ?? 'default'}';

/// Affiche la page après connexion si l'utilisateur n'a pas encore été invité
/// à activer les notifications ou l'exemption batterie.
Future<bool> shouldShowBrandSetup() async {
  if (!Platform.isAndroid || !AuthService.isAuthenticated) return false;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_userPromptedKey()) == true) return false;
  final notifOk = await ScheduleNotificationService.areNotificationsEnabled();
  if (!notifOk) return true;
  final batteryOk =
      await ScheduleNotificationService.isBatteryOptimizationExempted();
  if (!batteryOk) return true;
  return false;
}

Future<void> markBrandSetupDone() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_kBrandSetupDone, true);
  await prefs.setBool(_userPromptedKey(), true);
}

// ─────────────────────────────────────────────────────────────────────────────

class BrandSetupPage extends StatefulWidget {
  final VoidCallback onDone;
  const BrandSetupPage({super.key, required this.onDone});

  @override
  State<BrandSetupPage> createState() => _BrandSetupPageState();
}

class _BrandSetupPageState extends State<BrandSetupPage>
    with WidgetsBindingObserver {
  bool _batteryOk = false;
  bool _notifOk = true;
  bool _fadeOut = false; // Déclenche le fondu de sortie

  bool get _allOk => _batteryOk && _notifOk;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quand l'utilisateur revient après avoir validé une popup Android
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    final battery =
        await ScheduleNotificationService.isBatteryOptimizationExempted();
    final notif = await ScheduleNotificationService.areNotificationsEnabled();
    if (!mounted) return;
    setState(() {
      _batteryOk = battery;
      _notifOk = notif;
    });
    // Permissions déjà accordées → fermeture automatique avec fondu
    if (battery && notif) {
      setState(() => _fadeOut = true);
      await Future.delayed(const Duration(milliseconds: 250));
      if (mounted) _done();
    }
  }

  Future<void> _requestBattery() async {
    await ScheduleNotificationService.requestBatteryOptimizationExemption();
    await Future.delayed(const Duration(milliseconds: 600));
    await _checkPermissions();
  }

  Future<void> _requestNotif() async {
    await ScheduleNotificationService.requestNotificationsOnly();
    await Future.delayed(const Duration(milliseconds: 600));
    await _checkPermissions();
  }

  Future<void> _done() async {
    await markBrandSetupDone();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return AnimatedOpacity(
      opacity: _fadeOut ? 0.0 : 1.0,
      duration: const Duration(milliseconds: 250),
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.lg,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 480,
                      minHeight: constraints.maxHeight - AppSpacing.lg * 2,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Icône
                        Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            color: _allOk
                                ? c.success.withValues(alpha: 0.12)
                                : c.primary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _allOk
                                ? Icons.check_circle_rounded
                                : Icons.notifications_active_rounded,
                            color: _allOk ? c.success : c.primary,
                            size: 48,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        // Titre
                        Text(
                          _allOk
                              ? context.t('splash.setup_ready_title')
                              : context.t('splash.setup_needed_title'),
                          style: context.text.headlineMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),

                        // Sous-titre
                        Text(
                          _allOk
                              ? context.t('splash.setup_ready_sub')
                              : context.t('splash.setup_needed_sub'),
                          style: context.text.bodyLarge?.copyWith(height: 1.55),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),

                        // Carte notifications (avec liste claire des raisons)
                        if (!_notifOk) ...[
                          _PermissionCard(
                            icon: Icons.notifications_rounded,
                            title: context.t('splash.notif_title'),
                            description: context.t('splash.notif_desc'),
                            reasons: [
                              context.t('permissions.notif_why_1'),
                              context.t('permissions.notif_why_2'),
                              context.t('permissions.notif_why_3'),
                            ],
                            buttonLabel: context.t('splash.notif_btn'),
                            onTap: _requestNotif,
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Carte batterie
                        if (!_batteryOk) ...[
                          _PermissionCard(
                            icon: Icons.battery_charging_full_rounded,
                            title: context.t('splash.battery_title'),
                            description: context.t('splash.battery_desc'),
                            buttonLabel: context.t('splash.battery_btn'),
                            onTap: _requestBattery,
                          ),
                          const SizedBox(height: 12),
                        ],

                        const SizedBox(height: AppSpacing.lg),

                        // Bouton terminer / plus tard
                        AppButton(
                          label: _allOk
                              ? context.t('splash.lets_go')
                              : context.t('permissions.later_btn'),
                          icon: _allOk
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          fullWidth: true,
                          variant: _allOk
                              ? AppButtonVariant.primary
                              : AppButtonVariant.tonal,
                          color: _allOk ? c.success : null,
                          onPressed: _done,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ), // Scaffold
    ); // AnimatedOpacity
  }
}

// ─── Widget carte de permission ───────────────────────────────────────────────

class _PermissionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final List<String> reasons;
  final String buttonLabel;
  final VoidCallback onTap;

  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.description,
    this.reasons = const [],
    required this.buttonLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Icon(icon, color: c.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: context.text.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(description, style: context.text.bodyMedium),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final reason in reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        size: 15,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        reason,
                        style: context.text.bodySmall?.copyWith(
                          color: c.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          AppButton(
            label: buttonLabel,
            icon: Icons.open_in_new_rounded,
            fullWidth: true,
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}
