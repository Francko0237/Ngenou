import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

class TutorialService {
  static const List<String> _allTutorialIds = [
    'decouvrir_tab',
    'communaute_tab',
    'dashboard',
    'quotidien_tab',
    'course_chapters',
    'lecon_page',
    'daily_defis',
    'parametres',
    'tasks_hub',
  ];

  static String get _uid => AuthService.currentUser?.id ?? 'guest';

  static String _normalizeId(String? tutorialId) =>
      (tutorialId == null || tutorialId == 'dashboard')
          ? 'dashboard'
          : tutorialId;

  static String _formatKey([String? tutorialId]) =>
      'tutorial_done_${_normalizeId(tutorialId)}_$_uid';

  /// Retourne true si le tutoriel n'a jamais été complété pour cet utilisateur.
  static Future<bool> shouldShow([String? tutorialId]) async {
    if (!AuthService.isAuthenticated) return false;
    final prefs = await SharedPreferences.getInstance();
    final key = _formatKey(tutorialId);
    return !(prefs.getBool(key) ?? false);
  }

  /// Marque le tutoriel comme complété pour l'utilisateur courant.
  static Future<void> markDone([String? tutorialId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_formatKey(tutorialId), true);
  }

  /// Marque tous les tutoriels comme complétés pour l'utilisateur courant
  /// (utile pour un utilisateur de retour qui se reconnecte sur un nouvel appareil).
  static Future<void> markAllDoneForCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    for (final id in _allTutorialIds) {
      await prefs.setBool(_formatKey(id), true);
    }
  }

  /// Réinitialise pour revoir le tuto.
  static Future<void> reset([String? tutorialId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_formatKey(tutorialId));
  }

  /// Réinitialise tous les tutoriels de l'utilisateur courant (et les anciennes clés globales).
  static Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = _uid;
    final keys = prefs
        .getKeys()
        .where(
          (k) =>
              (k.startsWith('tutorial_done_') && k.endsWith('_$uid')) ||
              k == 'tutorial_done_v1' ||
              k == 'tutorial_done_dashboard_v1' ||
              (k.startsWith('tutorial_done_') && k.endsWith('_v1')),
        )
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }
}
