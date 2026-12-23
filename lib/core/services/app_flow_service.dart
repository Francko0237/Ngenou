import 'package:flutter/foundation.dart';

/// Coordinateur léger du flux de démarrage, d'authentification et d'onboarding.
/// Empêche les collisions entre SplashOverlay, InitialSyncOverlay,
/// OnboardingPage, BrandSetupPage et les tutoriels contextuels de l'accueil.
class AppFlowService {
  AppFlowService._();

  static bool _splashVisible = true;
  static bool _shellOverlayActive = true;

  /// Vrai tant qu'un overlay bloquant (splash, sync initiale, onboarding ou
  /// configuration des permissions) recouvre l'écran principal.
  static final ValueNotifier<bool> overlaysBlockingNotifier =
      ValueNotifier<bool>(true);

  /// Incrémenté à chaque changement global de la checklist "Premiers pas"
  /// (ignorer, réinitialiser depuis les paramètres, etc.).
  static final ValueNotifier<int> checklistVersionNotifier =
      ValueNotifier<int>(0);

  /// Incrémenté lorsque les données sociales (groupes, amis, invitations, DM)
  /// doivent être rafraîchies sans action manuelle.
  static final ValueNotifier<int> socialDataVersionNotifier =
      ValueNotifier<int>(0);

  static String? _pendingWelcomeBackName;

  static void setSplashVisible(bool visible) {
    _splashVisible = visible;
    _recompute();
  }

  static void setShellOverlayActive(bool active) {
    _shellOverlayActive = active;
    _recompute();
  }

  static void _recompute() {
    final next = _splashVisible || _shellOverlayActive;
    if (overlaysBlockingNotifier.value != next) {
      overlaysBlockingNotifier.value = next;
    }
  }

  static void setPendingWelcomeBack(String name) {
    _pendingWelcomeBackName = name.trim().isEmpty ? null : name.trim();
  }

  static String? consumePendingWelcomeBack() {
    final value = _pendingWelcomeBackName;
    _pendingWelcomeBackName = null;
    return value;
  }

  static void notifyChecklistChanged() {
    checklistVersionNotifier.value++;
  }

  static void notifySocialDataChanged() {
    socialDataVersionNotifier.value++;
  }
}
