import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/locale_provider.dart';

/// Module de traduction centralisé basé sur des fichiers JSON (`assets/l10n/{code}.json`)
/// avec aplatissement automatique des clés imbriquées (`section.sous_section.cle`)
/// et substitution de paramètres `{param}`.
class AppL10n {
  AppL10n._();

  static final Map<String, Map<String, String>> _dictionaries = {};
  static bool _loaded = false;

  static bool get isLoaded => _loaded;
  static Map<String, String> get frKeys =>
      Map.unmodifiable(_dictionaries['fr'] ?? const {});
  static Map<String, String> get enKeys =>
      Map.unmodifiable(_dictionaries['en'] ?? const {});
  static Map<String, String> keysFor(String code) =>
      Map.unmodifiable(_dictionaries[code] ?? const {});

  /// Charge tous les dictionnaires JSON supportés depuis les assets en parallèle.
  static Future<void> load({AssetBundle? bundle}) async {
    final source = bundle ?? rootBundle;
    final loadedMap = <String, Map<String, String>>{};

    await Future.wait(
      LocaleProvider.supportedLanguages.map((lang) async {
        final code = lang.code;
        try {
          final raw = await source.loadString('assets/l10n/$code.json');
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          loadedMap[code] = _flatten(decoded);
        } catch (e) {
          if (code == 'fr' || code == 'en') {
            rethrow;
          }
          debugPrint('[AppL10n] Failed to load $code.json (fallback to en/fr): $e');
        }
      }),
    );

    _dictionaries
      ..clear()
      ..addAll(loadedMap);
    _loaded = true;
  }

  /// Charge directement à partir de chaînes JSON (utile pour les tests unitaires).
  static void loadFromJsonStrings({
    required String frJson,
    required String enJson,
    Map<String, String>? extraJsons,
  }) {
    _dictionaries.clear();
    _dictionaries['fr'] = _flatten(jsonDecode(frJson) as Map<String, dynamic>);
    _dictionaries['en'] = _flatten(jsonDecode(enJson) as Map<String, dynamic>);
    if (extraJsons != null) {
      for (final entry in extraJsons.entries) {
        _dictionaries[entry.key] =
            _flatten(jsonDecode(entry.value) as Map<String, dynamic>);
      }
    }
    _loaded = true;
  }

  static Map<String, String> _flatten(
    Map<String, dynamic> map, [
    String prefix = '',
  ]) {
    final out = <String, String>{};
    for (final entry in map.entries) {
      final key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
      final val = entry.value;
      if (val is Map<String, dynamic>) {
        out.addAll(_flatten(val, key));
      } else if (val != null) {
        out[key] = val.toString();
      }
    }
    return out;
  }

  /// Traduit une clé selon la langue active (fallback : lang → en → fr → clé brute).
  static String tr(String key, [Map<String, String>? params]) {
    final code = LocaleProvider.currentLanguageCode;
    return trForCode(key, code, params);
  }

  /// Traduit une clé si les dictionnaires JSON sont chargés, sinon retourne
  /// [fallback] avec substitution des paramètres `{param}`.
  static String trOr(
    String key,
    String fallback, [
    Map<String, String>? params,
  ]) {
    final hasKey = _dictionaries.values.any((m) => m.containsKey(key));
    if (_loaded && hasKey) {
      return tr(key, params);
    }
    var text = fallback;
    if (params != null && params.isNotEmpty) {
      for (final entry in params.entries) {
        text = text.replaceAll('{${entry.key}}', entry.value);
      }
    }
    return text;
  }

  /// Traduit une clé pour un code de langue explicite (fallback : lang → en → fr → clé brute).
  static String trForCode(
    String key,
    String langCode, [
    Map<String, String>? params,
  ]) {
    final primary = _dictionaries[langCode];
    final en = _dictionaries['en'];
    final fr = _dictionaries['fr'];
    var text = primary?[key] ?? en?[key] ?? fr?[key] ?? key;

    if (params != null && params.isNotEmpty) {
      for (final entry in params.entries) {
        text = text.replaceAll('{${entry.key}}', entry.value);
      }
    }
    return text;
  }
}

/// Raccourcis sur `BuildContext` pour accéder aux traductions JSON.
extension AppL10nContextExtension on BuildContext {
  /// Traduit une clé JSON en écoutant les changements de langue pendant `build()`.
  /// Si appelé hors `build()` (ex. `PopupMenuButton.itemBuilder` ou callback),
  /// bascule automatiquement en lecture seule pour éviter l'assertion Provider.
  String t(String key, [Map<String, String>? params]) {
    var canListen = true;
    assert(() {
      canListen = owner?.debugBuilding ?? false;
      return true;
    }());
    final String code;
    try {
      code = canListen
          ? watch<LocaleProvider>().languageCode
          : read<LocaleProvider>().languageCode;
    } catch (_) {
      return AppL10n.trForCode(key, LocaleProvider.currentLanguageCode, params);
    }
    return AppL10n.trForCode(key, code, params);
  }

  /// Traduit une clé JSON sans rebuild (callbacks, validateurs, SnackBars).
  String tRead(String key, [Map<String, String>? params]) {
    final String code;
    try {
      code = read<LocaleProvider>().languageCode;
    } catch (_) {
      return AppL10n.trForCode(key, LocaleProvider.currentLanguageCode, params);
    }
    return AppL10n.trForCode(key, code, params);
  }
}
