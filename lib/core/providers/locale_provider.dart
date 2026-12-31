import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../localization/app_l10n.dart';
import '../services/auth_service.dart';

/// Métadonnées d'une langue officiellement supportée par Ngenou.
class AppLanguageOption {
  final String code;
  final String nativeName;
  final String englishName;
  final String shortLabel;
  final String ttsLocale;
  final String sttLocale;
  final String espeakCode;
  final bool isRtl;

  const AppLanguageOption({
    required this.code,
    required this.nativeName,
    required this.englishName,
    required this.shortLabel,
    required this.ttsLocale,
    required this.sttLocale,
    required this.espeakCode,
    this.isRtl = false,
  });
}

/// Gère la langue de l'application parmi les 8 langues mondiales supportées.
///
/// Règles :
/// 1. Premier lancement (aucune valeur locale) : détecte la langue de l'appareil
///    si elle correspond à une langue supportée, sinon 'en'.
/// 2. Lancements suivants : plus de détection automatique de l'appareil.
/// 3. Connexion / récupération de compte : si le compte Supabase possède une
///    `preferred_language` supportée, elle écrase la préférence locale.
///    Sinon, la préférence locale courante est enregistrée dans le compte.
/// 4. Changement explicite (page d'authentification ou paramètres) : met à jour
///    le cache local et synchronise vers Supabase si l'utilisateur est connecté.
class LocaleProvider extends ChangeNotifier {
  static const String prefKey = 'app_language_code';

  static const List<AppLanguageOption> supportedLanguages = [
    AppLanguageOption(
      code: 'fr',
      nativeName: 'Français',
      englishName: 'French',
      shortLabel: 'FR',
      ttsLocale: 'fr-FR',
      sttLocale: 'fr_FR',
      espeakCode: 'fr',
    ),
    AppLanguageOption(
      code: 'en',
      nativeName: 'English',
      englishName: 'English',
      shortLabel: 'EN',
      ttsLocale: 'en-US',
      sttLocale: 'en_US',
      espeakCode: 'en',
    ),
    AppLanguageOption(
      code: 'es',
      nativeName: 'Español',
      englishName: 'Spanish',
      shortLabel: 'ES',
      ttsLocale: 'es-ES',
      sttLocale: 'es_ES',
      espeakCode: 'es',
    ),
    AppLanguageOption(
      code: 'de',
      nativeName: 'Deutsch',
      englishName: 'German',
      shortLabel: 'DE',
      ttsLocale: 'de-DE',
      sttLocale: 'de_DE',
      espeakCode: 'de',
    ),
    AppLanguageOption(
      code: 'ar',
      nativeName: 'العربية',
      englishName: 'Arabic',
      shortLabel: 'AR',
      ttsLocale: 'ar-SA',
      sttLocale: 'ar_SA',
      espeakCode: 'ar',
      isRtl: true,
    ),
    AppLanguageOption(
      code: 'hi',
      nativeName: 'हिन्दी',
      englishName: 'Hindi',
      shortLabel: 'HI',
      ttsLocale: 'hi-IN',
      sttLocale: 'hi_IN',
      espeakCode: 'hi',
    ),
    AppLanguageOption(
      code: 'pt',
      nativeName: 'Português',
      englishName: 'Portuguese',
      shortLabel: 'PT',
      ttsLocale: 'pt-BR',
      sttLocale: 'pt_BR',
      espeakCode: 'pt',
    ),
    AppLanguageOption(
      code: 'zh',
      nativeName: '中文',
      englishName: 'Simplified Chinese',
      shortLabel: 'ZH',
      ttsLocale: 'zh-CN',
      sttLocale: 'zh_CN',
      espeakCode: 'cmn',
    ),
  ];

  static final Set<String> supportedCodes =
      supportedLanguages.map((l) => l.code).toSet();

  static bool isSupported(String? code) {
    if (code == null) return false;
    final clean = code.toLowerCase().trim();
    return supportedCodes.contains(clean);
  }

  /// Normalise un code ou nom de langue (ex: 'zh-Hans', 'pt_PT', 'es-419', 'spanish')
  /// vers l'un des 8 codes supportés. Fallback : 'en'.
  static String normalizeCode(String? raw) {
    final s = (raw ?? '').toLowerCase().trim();
    if (s.isEmpty) return 'en';
    final base = s.split(RegExp(r'[-_]')).first;
    if (supportedCodes.contains(base)) return base;

    if (s.startsWith('fran') || s.startsWith('fren')) return 'fr';
    if (s.startsWith('angl') || s.startsWith('engl')) return 'en';
    if (s.startsWith('espa') || s.startsWith('span')) return 'es';
    if (s.startsWith('alle') || s.startsWith('deut') || s.startsWith('germ')) {
      return 'de';
    }
    if (s.startsWith('arab') || s.contains('العربية')) return 'ar';
    if (s.startsWith('hind') || s.startsWith('indi') || s.contains('हिन्दी')) {
      return 'hi';
    }
    if (s.startsWith('port')) return 'pt';
    if (s.startsWith('chin') || s.startsWith('mand') || s.contains('中文')) {
      return 'zh';
    }
    return 'en';
  }

  static AppLanguageOption optionFor(String? code) {
    final normalized = normalizeCode(code);
    return supportedLanguages.firstWhere(
      (l) => l.code == normalized,
      orElse: () => supportedLanguages[1], // en
    );
  }

  static String _currentCode = 'en';
  static LocaleProvider? _instance;

  /// Accès synchrone global pour les services sans BuildContext (prompts IA, TTS, erreurs…).
  static String get currentLanguageCode => _currentCode;
  static AppLanguageOption get currentOption => optionFor(_currentCode);
  static bool get isFrenchGlobal => _currentCode == 'fr';
  /// Rétrocompatible : vrai pour toute langue non française afin que les textes
  /// binaires `context.tr(fr, en)` et modules intégrés basculent en anglais international.
  static bool get isEnglishGlobal => _currentCode != 'fr';
  static bool get isExactEnglishGlobal => _currentCode == 'en';
  static bool get isRtlGlobal => currentOption.isRtl;
  static LocaleProvider? get instance => _instance;

  /// Utilitaire de test pour définir le code courant sans SharedPreferences.
  @visibleForTesting
  static void setCurrentLanguageCodeForTest(String code) {
    _currentCode = normalizeCode(code);
  }

  Locale _locale;

  LocaleProvider._(this._locale) {
    _currentCode = _locale.languageCode;
    _instance = this;
  }

  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;
  AppLanguageOption get option => optionFor(_locale.languageCode);
  bool get isFrench => _locale.languageCode == 'fr';
  /// Rétrocompatible : vrai pour toute langue non française (fallback anglais pour `tr(fr, en)`).
  bool get isEnglish => _locale.languageCode != 'fr';
  bool get isExactEnglish => _locale.languageCode == 'en';
  bool get isRtl => option.isRtl;
  TextDirection get textDirection =>
      isRtl ? TextDirection.rtl : TextDirection.ltr;

  /// Initialise les dictionnaires JSON puis le provider depuis SharedPreferences,
  /// avec détection unique au 1er lancement.
  static Future<LocaleProvider> create({String? deviceLanguageOverride}) async {
    if (!AppL10n.isLoaded) {
      await AppL10n.load();
    }

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(prefKey);

    if (saved != null && isSupported(saved)) {
      return LocaleProvider._(Locale(saved.toLowerCase().trim()));
    }

    // Premier lancement uniquement : détection de la langue de l'appareil
    String detected = 'en';
    try {
      final rawLang = (deviceLanguageOverride ??
              PlatformDispatcher.instance.locale.languageCode)
          .toLowerCase()
          .trim();
      final base = rawLang.split(RegExp(r'[-_]')).first;
      detected = isSupported(base) ? base : 'en';
    } catch (_) {
      detected = 'en';
    }

    await prefs.setString(prefKey, detected);
    return LocaleProvider._(Locale(detected));
  }

  /// Change explicitement la langue vers l'un des 8 codes supportés,
  /// la persiste localement et l'enregistre dans Supabase si connecté et [syncToDb] == true.
  Future<void> setLanguage(String code, {bool syncToDb = true}) async {
    final normalized = normalizeCode(code);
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
    final clean = code.toLowerCase().trim();
    if (!isSupported(clean)) return;
    _currentCode = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, clean);

    final inst = _instance;
    if (inst != null && inst._locale.languageCode != clean) {
      inst._locale = Locale(clean);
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
