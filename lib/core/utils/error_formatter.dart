import '../localization/app_l10n.dart';

/// Indique si [error] correspond à un problème de réseau / connectivité.
bool isNetworkError(Object error) {
  final raw = error.toString().toLowerCase();
  return raw.contains('socketexception') ||
      raw.contains('failed host lookup') ||
      raw.contains('network is unreachable') ||
      raw.contains('connection refused') ||
      raw.contains('connection reset') ||
      raw.contains('no route to host') ||
      raw.contains('network error') ||
      raw.contains('no internet') ||
      raw.contains('clientexception') ||
      raw.contains('xmlhttprequest') ||
      raw.contains('handshakeexception') ||
      raw.contains('timeout') ||
      raw.contains('timed out') ||
      raw.contains('errno = 101') ||
      raw.contains('errno = 111') ||
      raw.contains('errno = 121') ||
      raw.contains('errno = 7');
}

/// Traduit une exception technique en message lisible pour l'utilisateur.
/// Catégorise les erreurs par type (réseau, API, timeout, etc.)
/// pour afficher un message clair au lieu du détail technique.
String formatUserError(Object error) {
  final raw = error.toString().toLowerCase();

  // ── Connexion / réseau ──────────────────────────────────────────────────
  if (raw.contains('socketexception') ||
      raw.contains('failed host lookup') ||
      raw.contains('network is unreachable') ||
      raw.contains('connection refused') ||
      raw.contains('connection reset') ||
      raw.contains('no route to host') ||
      raw.contains('network error') ||
      raw.contains('no internet') ||
      raw.contains('clientexception') ||
      raw.contains('xmlhttprequest') ||
      raw.contains('handshakeexception') ||
      raw.contains('errno = 101') || // ENETUNREACH
      raw.contains('errno = 111') || // ECONNREFUSED
      raw.contains('errno = 121') || // ERROR_SEM_TIMEOUT
      raw.contains('errno = 7')) {
    return AppL10n.tr('errors.network');
  }

  // ── Timeout ─────────────────────────────────────────────────────────────
  if (raw.contains('timeout') ||
      raw.contains('timed out') ||
      raw.contains('timeoutexception')) {
    return AppL10n.tr('errors.timeout');
  }

  // ── Stockage / Fichiers ─────────────────────────────────────────────────
  if (raw.contains('storageexception') || raw.contains('payload too large')) {
    if (raw.contains('maximum allowed size') || raw.contains('too large') || raw.contains('413')) {
      return AppL10n.tr('errors.file_too_large');
    }
    if (raw.contains('mime type') || raw.contains('not allowed')) {
      return AppL10n.tr('errors.file_format_not_allowed');
    }
    return AppL10n.tr('errors.file_upload_failed');
  }

  // ── Permissions / RLS / Auth ────────────────────────────────────────────
  if (raw.contains('row-level security') ||
      raw.contains('permission denied') ||
      raw.contains('42501')) {
    return AppL10n.tr('errors.permission_denied');
  }

  if (raw.contains('user from sub claim') ||
      raw.contains('user_not_found') ||
      raw.contains('session_not_found') ||
      raw.contains('invalid_claim')) {
    return AppL10n.tr('errors.app_reset');
  }

  if (raw.contains('jwt expired') ||
      raw.contains('refresh_token') ||
      raw.contains('session')) {
    if (raw.contains('expired') || raw.contains('invalid')) {
      return AppL10n.tr('errors.session_expired');
    }
  }

  if (raw.contains('duplicate key') || raw.contains('unique constraint') || raw.contains('23505')) {
    return AppL10n.tr('errors.already_exists');
  }

  // ── Edge Function Supabase ──────────────────────────────────────────────
  if (raw.contains('functionsexception') ||
      raw.contains('functions') && raw.contains('invoke') ||
      raw.contains('edge function') ||
      raw.contains('non-2xx status code') ||
      raw.contains('failed to send')) {
    return AppL10n.tr('errors.ai_unreachable');
  }

  // ── Supabase générique ──────────────────────────────────────────────────
  if (raw.contains('postgrestexception') ||
      raw.contains('supabase') && raw.contains('error')) {
    return AppL10n.tr('errors.server_communication');
  }

  // ── Clé API manquante ────────────────────────────────────────────────────
  if (raw.contains('clé api') ||
      raw.contains('api key') ||
      raw.contains('non configurée') ||
      raw.contains('dart-define')) {
    return AppL10n.tr('errors.ai_not_configured');
  }

  // ── Erreur API (code HTTP) ───────────────────────────────────────────────
  if (raw.contains('erreur api 401') ||
      raw.contains('status code 401') ||
      raw.contains('unauthorized')) {
    return AppL10n.tr('errors.unauthorized');
  }

  if (raw.contains('erreur api 429') ||
      raw.contains('status code 429') ||
      raw.contains('rate limit') ||
      raw.contains('too many requests')) {
    return AppL10n.tr('errors.rate_limit');
  }

  if (raw.contains('erreur api 5') ||
      raw.contains('status code 5') ||
      raw.contains('server error') ||
      raw.contains('internal server')) {
    return AppL10n.tr('errors.server_unavailable');
  }

  // ── Réponse vide ────────────────────────────────────────────────────────
  if (raw.contains('réponse vide') ||
      raw.contains('empty response') ||
      raw.contains('choices.isempty')) {
    return AppL10n.tr('errors.empty_response');
  }

  // ── JSON invalide ────────────────────────────────────────────────────────
  if (raw.contains('jsondecodeerror') ||
      raw.contains('formatexception') ||
      raw.contains('invalid json') ||
      raw.contains('unexpected character')) {
    return AppL10n.tr('errors.invalid_generated_json');
  }

  // ── Alarmes exactes ──────────────────────────────────────────────────────
  if (raw.contains('exact_alarms_not_permitted')) {
    return AppL10n.tr('errors.exact_alarms_not_permitted');
  }

  // ── Pas de matières ─────────────────────────────────────────────────────
  if (raw.contains('aucune matière') || raw.contains('no module')) {
    return AppL10n.tr('errors.no_courses_for_challenges');
  }

  // ── Erreur générique lisible (déjà formatée par le dev) ─────────────────
  // Si le message commence par une majuscule et ne contient pas de stack trace
  // ni de noms de classes Java/Dart, on l'affiche tel quel.
  final cleaned = error
      .toString()
      .replaceAll('Exception: ', '')
      .replaceAll('Error: ', '')
      .trim();

  if (cleaned.length < 120 &&
      !cleaned.contains('at ') &&
      !cleaned.contains('.dart:') &&
      !cleaned.contains('package:')) {
    return cleaned;
  }

  // ── Fallback générique ──────────────────────────────────────────────────
  return AppL10n.tr('errors.unexpected');
}
