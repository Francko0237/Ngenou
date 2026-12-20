import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../localization/app_l10n.dart';
import '../services/auth_service.dart';

/// Gère la langue de l'application ('fr' ou 'en').
///
/// Règles :
/// 1. Premier lancement (aucune valeur locale) : détecte la langue de l'appareil
///    ('fr' si français, 'en' sinon y compris langue inconnue/non détectée),
///    puis enregistre ce choix dans SharedPreferences.
/// 2. Lancements suivants : plus de détection automatique de l'appareil.
/// 3. Connexion / récupération de compte : si le compte Supabase possède une
///    `preferred_language` ('fr' ou 'en'), elle écrase la préférence locale.
///    Sinon, la préférence locale courante est enregistrée dans le compte.
/// 4. Changement explicite (page d'authentification ou paramètres) : met à jour
///    le cache local et synchronise vers Supabase si l'utilisateur est connecté.
class LocaleProvider extends ChangeNotifier {
  static const String prefKey = 'app_language_code';

  static String _currentCode = 'en';
  static LocaleProvider? _instance;

  /// Accès synchrone global pour les services sans BuildContext (prompts IA, TTS, erreurs…).
  static String get currentLanguageCode => _currentCode;
  static bool get isEnglishGlobal => _currentCode == 'en';
  static bool get isFrenchGlobal => _currentCode == 'fr';
  static LocaleProvider? get instance => _instance;

  /// Utilitaire de test pour définir le code courant sans SharedPreferences.
  @visibleForTesting
  static void setCurrentLanguageCodeForTest(String code) {
    _currentCode = code == 'fr' ? 'fr' : 'en';
  }

  Locale _locale;

  LocaleProvider._(this._locale) {
    _currentCode = _locale.languageCode;
    _instance = this;
  }

  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;
  bool get isEnglish => _locale.languageCode == 'en';
  bool get isFrench => _locale.languageCode == 'fr';

  /// Initialise les dictionnaires JSON puis le provider depuis SharedPreferences,
  /// avec détection unique au 1er lancement.
  static Future<LocaleProvider> create({String? deviceLanguageOverride}) async {
    if (!AppL10n.isLoaded) {
      await AppL10n.load();
    }

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(prefKey);

    if (saved == 'fr' || saved == 'en') {
      return LocaleProvider._(Locale(saved!));
    }

    // Premier lancement uniquement : détection de la langue de l'appareil
    String detected = 'en';
    try {
      final rawLang = (deviceLanguageOverride ??
              PlatformDispatcher.instance.locale.languageCode)
          .toLowerCase()
          .trim();
      detected = rawLang == 'fr' ? 'fr' : 'en';
    } catch (_) {
      detected = 'en';
    }

    await prefs.setString(prefKey, detected);
    return LocaleProvider._(Locale(detected));
  }

  /// Change explicitement la langue ('fr' ou 'en'), la persiste localement
  /// et l'enregistre dans Supabase si l'utilisateur est connecté et [syncToDb] == true.
  Future<void> setLanguage(String code, {bool syncToDb = true}) async {
    final normalized = code == 'fr' ? 'fr' : 'en';
    final changed = _locale.languageCode != normalized;

    _locale = Locale(normalized);
    _currentCode = normalized;
    if (changed) {
      notifyListeners();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, normalized);

    if (syncToDb && AuthService.isAuthenticated) {
      // Sauvegarde distante non bloquante (mode hors-ligne toléré)
      AuthService.updatePreferredLanguage(normalized).catchError((_) {});
    }
  }

  /// Applique la langue provenant de Supabase sans la réécrire en base.
  static Future<void> applyRemoteLanguage(String code) async {
    if (code != 'fr' && code != 'en') return;
    _currentCode = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, code);

    final inst = _instance;
    if (inst != null && inst._locale.languageCode != code) {
      inst._locale = Locale(code);
      inst.notifyListeners();
    }
  }
}

/// Raccourcis rétrocompatibles `context.tr(fr, en)` sur BuildContext.
extension LocaleContextExtension on BuildContext {
  bool get isEn => watch<LocaleProvider>().isEnglish;
  bool get isEnRead => read<LocaleProvider>().isEnglish;

  String tr(String fr, String en) => watch<LocaleProvider>().isEnglish ? en : fr;
  String trRead(String fr, String en) =>
      read<LocaleProvider>().isEnglish ? en : fr;
}
