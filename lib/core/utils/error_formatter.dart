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
    return 'Pas de connexion internet ou serveur inaccessible. Vérifiez votre réseau et réessayez.';
  }

  // ── Timeout ─────────────────────────────────────────────────────────────
  if (raw.contains('timeout') ||
      raw.contains('timed out') ||
      raw.contains('timeoutexception')) {
    return 'La connexion a pris trop de temps. Vérifiez votre réseau et réessayez.';
  }

  // ── Stockage / Fichiers ─────────────────────────────────────────────────
  if (raw.contains('storageexception') || raw.contains('payload too large')) {
    if (raw.contains('maximum allowed size') || raw.contains('too large') || raw.contains('413')) {
      return 'Le fichier est trop volumineux. Choisissez un fichier plus léger.';
    }
    if (raw.contains('mime type') || raw.contains('not allowed')) {
      return 'Ce format de fichier n\'est pas autorisé.';
    }
    return 'Impossible d\'envoyer le fichier pour le moment. Réessayez.';
  }

  // ── Permissions / RLS / Auth ────────────────────────────────────────────
  if (raw.contains('row-level security') ||
      raw.contains('permission denied') ||
      raw.contains('42501')) {
    return 'Vous n\'avez pas l\'autorisation d\'effectuer cette action.';
  }

  if (raw.contains('user from sub claim') ||
      raw.contains('user_not_found') ||
      raw.contains('session_not_found') ||
      raw.contains('invalid_claim')) {
    return "L'application a été réinitialisée. Veuillez vous reconnecter ou créer un nouveau compte.";
  }

  if (raw.contains('jwt expired') ||
      raw.contains('refresh_token') ||
      raw.contains('session')) {
    if (raw.contains('expired') || raw.contains('invalid')) {
      return 'Votre session a expiré. Reconnectez-vous pour continuer.';
    }
  }

  if (raw.contains('duplicate key') || raw.contains('unique constraint') || raw.contains('23505')) {
    return 'Cette action ou cet élément existe déjà.';
  }

  // ── Edge Function Supabase ──────────────────────────────────────────────
  if (raw.contains('functionsexception') ||
      raw.contains('functions') && raw.contains('invoke') ||
      raw.contains('edge function') ||
      raw.contains('non-2xx status code') ||
      raw.contains('failed to send')) {
    return 'Le service IA est temporairement inaccessible. Vérifiez votre connexion et réessayez.';
  }

  // ── Supabase générique ──────────────────────────────────────────────────
  if (raw.contains('postgrestexception') ||
      raw.contains('supabase') && raw.contains('error')) {
    return 'Erreur de communication avec le serveur. Réessayez.';
  }

  // ── Clé API manquante ────────────────────────────────────────────────────
  if (raw.contains('clé api') ||
      raw.contains('api key') ||
      raw.contains('non configurée') ||
      raw.contains('dart-define')) {
    return 'Le service IA n\'est pas encore configuré sur le serveur.';
  }

  // ── Erreur API (code HTTP) ───────────────────────────────────────────────
  if (raw.contains('erreur api 401') ||
      raw.contains('status code 401') ||
      raw.contains('unauthorized')) {
    return 'Accès refusé ou session expirée. Veuillez vous reconnecter ou relancer l\'application.';
  }

  if (raw.contains('erreur api 429') ||
      raw.contains('status code 429') ||
      raw.contains('rate limit') ||
      raw.contains('too many requests')) {
    return 'Trop de requêtes envoyées. Attendez quelques secondes puis réessayez.';
  }

  if (raw.contains('erreur api 5') ||
      raw.contains('status code 5') ||
      raw.contains('server error') ||
      raw.contains('internal server')) {
    return 'Le service est temporairement indisponible. Réessayez dans quelques instants.';
  }

  // ── Réponse vide ────────────────────────────────────────────────────────
  if (raw.contains('réponse vide') ||
      raw.contains('empty response') ||
      raw.contains('choices.isempty')) {
    return 'Le service n\'a pas pu générer une réponse. Veuillez réessayer.';
  }

  // ── JSON invalide ────────────────────────────────────────────────────────
  if (raw.contains('jsondecodeerror') ||
      raw.contains('formatexception') ||
      raw.contains('invalid json') ||
      raw.contains('unexpected character')) {
    return 'La structure du contenu généré n\'a pas pu être validée. Veuillez relancer la génération.';
  }

  // ── Alarmes exactes ──────────────────────────────────────────────────────
  if (raw.contains('exact_alarms_not_permitted')) {
    return 'Autorisez les alarmes exactes : Paramètres → Applications → Ngenou → Alarmes et rappels.';
  }

  // ── Pas de matières ─────────────────────────────────────────────────────
  if (raw.contains('aucune matière') || raw.contains('no module')) {
    return 'Aucun cours trouvé. Ajoutez d\'abord un cours ou un projet pour générer des défis.';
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
  return 'Une erreur inattendue s\'est produite. Réessayez ou redémarrez l\'application.';
}
