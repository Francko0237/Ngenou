import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../localization/app_l10n.dart';
import '../services/connectivity_service.dart';
import '../theme/app_colors.dart';
import '../utils/error_formatter.dart';

/// Affiche un message flottant discret en bas demandant de se connecter à Internet.
void showOfflineRequiredSnackBar(
  BuildContext context, {
  String? message,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final text = message ?? AppL10n.tr('common.connect_internet_required');
  final isDark = Theme.of(context).brightness == Brightness.dark;

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      backgroundColor: isDark ? const Color(0xFF2B2D3A) : const Color(0xFF1F2430),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            color: Colors.white,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Vérifie la connexion internet avant une action d'écriture/modification.
/// Si hors-ligne, affiche immédiatement un message flottant en bas et retourne `false`.
bool requireOnline(BuildContext context, {String? message}) {
  bool online = true;
  try {
    online = Provider.of<ConnectivityService>(context, listen: false).hasConnection;
  } catch (_) {
    online = true;
  }
  if (!online) {
    showOfflineRequiredSnackBar(context, message: message);
    return false;
  }
  return true;
}

/// Affiche un message d'erreur lisible (sans jargon technique) avec bouton
/// « Réessayer » optionnel.
void showUserErrorSnackBar(
  BuildContext context,
  Object error, {
  VoidCallback? onRetry,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final friendly = formatUserError(error);
  final network = isNetworkError(error);

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 4),
      backgroundColor: AppColors.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(
        children: [
          Icon(
            network ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              friendly,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      action: onRetry == null
          ? null
          : SnackBarAction(
              label: AppL10n.tr('common.retry'),
              textColor: Colors.white,
              onPressed: onRetry,
            ),
    ),
  );
  if (onRetry != null) {
    Future.delayed(const Duration(seconds: 4), () {
      messenger.hideCurrentSnackBar();
    });
  }
}

/// Affiche un message de confirmation positif cohérent.
void showUserSuccessSnackBar(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      backgroundColor: AppColors.success,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Vue d'erreur centrée, claire et actionnable (connexion perdue ou erreur serveur).
class NgenouErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;
  final String? title;

  const NgenouErrorView({
    super.key,
    required this.error,
    this.onRetry,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final network = isNetworkError(error);
    final message = formatUserError(error);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: (network ? AppColors.warning : AppColors.error)
                      .withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  network
                      ? Icons.wifi_off_rounded
                      : Icons.cloud_off_rounded,
                  size: 38,
                  color: network ? AppColors.warning : AppColors.error,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title ??
                    (network
                        ? context.t('feedback.conn_impossible')
                        : context.t('feedback.generic_problem')),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(context.t('common.retry')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Vue d'état vide moderne et guidée.
class NgenouEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;

  const NgenouEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = accentColor ?? Theme.of(context).primaryColor;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: primary),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: onAction,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
