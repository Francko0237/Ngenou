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
/// 1. Premier lancement (ou mode `followSystem` actif) : détecte la langue
///    système via la liste ordonnée des locales de l'appareil (`locales`),
///    avec fallback `'en'` si aucune langue supportée n'est trouvée.
/// 2. Tant que `followSystem == true`, tout changement de langue système
///    (`didChangeLocales`) met automatiquement l'app à jour.
/// 3. Connexion / récupération de compte : si le compte Supabase possède une
///    `preferred_language` supportée, elle écrase la préférence locale.
///    Sinon, la préférence locale courante est enregistrée dans le compte.
/// 4. Changement manuel explicite : désactive `followSystem`, persiste le
///    choix localement et synchronise vers Supabase si connecté.
class LocaleProvider extends ChangeNotifier {
  static const String prefKey = 'app_language_code';
  static const String followSystemPrefKey = 'app_language_follow_system';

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

  /// Détecte la meilleure langue supportée à partir des locales système ordonnées.
  static String detectSystemLanguage({
    List<Locale>? localesOverride,
    String? deviceLanguageOverride,
  }) {
    if (deviceLanguageOverride != null) {
      final rawLang = deviceLanguageOverride.toLowerCase().trim();
      final base = rawLang.split(RegExp(r'[-_]')).first;
      return isSupported(base) ? base : 'en';
    }
    try {
      final candidates = localesOverride ??
          (PlatformDispatcher.instance.locales.isNotEmpty
              ? PlatformDispatcher.instance.locales
              : [PlatformDispatcher.instance.locale]);
      for (final loc in candidates) {
        final base =
            loc.languageCode.toLowerCase().trim().split(RegExp(r'[-_]')).first;
        if (isSupported(base)) return base;
      }
    } catch (_) {}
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
  bool _followSystem;

  LocaleProvider._(this._locale, {bool followSystem = false})
      : _followSystem = followSystem {
    _currentCode = _locale.languageCode;
    _instance = this;
  }

  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;
  bool get followSystem => _followSystem;
  AppLanguageOption get option => optionFor(_locale.languageCode);
  bool get isFrench => _locale.languageCode == 'fr';
  /// Rétrocompatible : vrai pour toute langue non française (fallback anglais pour `tr(fr, en)`).
  bool get isEnglish => _locale.languageCode != 'fr';
  bool get isExactEnglish => _locale.languageCode == 'en';
  bool get isRtl => option.isRtl;
  TextDirection get textDirection =>
      isRtl ? TextDirection.rtl : TextDirection.ltr;

  /// Initialise les dictionnaires JSON puis le provider depuis SharedPreferences,
  /// avec détection multi-locales au 1er lancement et suivi système tant que
  /// l'utilisateur n'a pas imposé de langue manuellement.
  static Future<LocaleProvider> create({
    String? deviceLanguageOverride,
    List<Locale>? deviceLocalesOverride,
  }) async {
    if (!AppL10n.isLoaded) {
      await AppL10n.load();
    }

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(prefKey);
    final savedFollow = prefs.getBool(followSystemPrefKey);

    if (saved == null || savedFollow == true) {
      final detected = detectSystemLanguage(
        localesOverride: deviceLocalesOverride,
        deviceLanguageOverride: deviceLanguageOverride,
      );
      await prefs.setBool(followSystemPrefKey, true);
      await prefs.setString(prefKey, detected);
      return LocaleProvider._(Locale(detected), followSystem: true);
    }

    if (isSupported(saved)) {
      return LocaleProvider._(
        Locale(saved.toLowerCase().trim()),
        followSystem: false,
      );
    }

    final detected = detectSystemLanguage(
      localesOverride: deviceLocalesOverride,
      deviceLanguageOverride: deviceLanguageOverride,
    );
    await prefs.setBool(followSystemPrefKey, true);
    await prefs.setString(prefKey, detected);
    return LocaleProvider._(Locale(detected), followSystem: true);
  }

  /// Change explicitement la langue vers l'un des 8 codes supportés,
  /// désactive le suivi automatique système, persiste localement et synchronise
  /// vers Supabase si l'utilisateur est connecté et [syncToDb] == true.
  Future<void> setLanguage(String code, {bool syncToDb = true}) async {
    final normalized = normalizeCode(code);
    final changed = _locale.languageCode != normalized || _followSystem;

    _followSystem = false;
    _locale = Locale(normalized);
    _currentCode = normalized;
    if (changed) {
      notifyListeners();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(followSystemPrefKey, false);
    await prefs.setString(prefKey, normalized);

    if (syncToDb && AuthService.isAuthenticated) {
      // Sauvegarde distante non bloquante (mode hors-ligne toléré)
      AuthService.updatePreferredLanguage(normalized).catchError((_) {});
    }
  }

  /// Active le suivi automatique de la langue système et applique immédiatement
  /// la langue détectée.
  Future<void> setFollowSystem({
    bool syncToDb = true,
    List<Locale>? localesOverride,
  }) async {
    final detected = detectSystemLanguage(localesOverride: localesOverride);
    final changed = !_followSystem || _locale.languageCode != detected;

    _followSystem = true;
    _locale = Locale(detected);
    _currentCode = detected;
    if (changed) {
      notifyListeners();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(followSystemPrefKey, true);
    await prefs.setString(prefKey, detected);

    if (syncToDb && AuthService.isAuthenticated) {
      AuthService.updatePreferredLanguage(detected).catchError((_) {});
    }
  }

  /// Réagit en temps réel aux changements de langue système (`didChangeLocales`)
  /// uniquement si le mode automatique système est actif.
  Future<void> handleSystemLocalesChanged(
    List<Locale>? locales, {
    bool syncToDb = true,
  }) async {
    if (!_followSystem) return;
    final detected = detectSystemLanguage(localesOverride: locales);
    if (detected == _locale.languageCode) return;

    _locale = Locale(detected);
    _currentCode = detected;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, detected);

    if (syncToDb) {
      try {
        if (AuthService.isAuthenticated) {
          AuthService.updatePreferredLanguage(detected).catchError((_) {});
        }
      } catch (_) {}
    }
  }

  /// Applique la langue provenant de Supabase sans la réécrire en base.
  static Future<void> applyRemoteLanguage(String code) async {
    final clean = code.toLowerCase().trim();
    if (!isSupported(clean)) return;
    _currentCode = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(followSystemPrefKey, false);
    await prefs.setString(prefKey, clean);

    final inst = _instance;
    if (inst != null) {
      final changed =
          inst._followSystem || inst._locale.languageCode != clean;
      inst._followSystem = false;
      inst._locale = Locale(clean);
      if (changed) {
        inst.notifyListeners();
      }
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
