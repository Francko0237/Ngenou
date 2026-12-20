import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/locale_provider.dart';

/// Module de traduction centralisé basé sur des fichiers JSON (`assets/l10n/fr.json`
/// et `assets/l10n/en.json`) avec aplatissement automatique des clés imbriquées
/// (`section.sous_section.cle`) et substitution de paramètres `{param}`.
class AppL10n {
  AppL10n._();

  static Map<String, String> _fr = {};
  static Map<String, String> _en = {};
  static bool _loaded = false;

  static bool get isLoaded => _loaded;
  static Map<String, String> get frKeys => Map.unmodifiable(_fr);
  static Map<String, String> get enKeys => Map.unmodifiable(_en);

  /// Charge les dictionnaires FR et EN depuis les assets JSON.
  static Future<void> load({AssetBundle? bundle}) async {
    final source = bundle ?? rootBundle;
    final frRaw = await source.loadString('assets/l10n/fr.json');
    final enRaw = await source.loadString('assets/l10n/en.json');
    loadFromJsonStrings(frJson: frRaw, enJson: enRaw);
  }

  /// Charge directement à partir de chaînes JSON (utile pour les tests unitaires).
  static void loadFromJsonStrings({
    required String frJson,
    required String enJson,
  }) {
    final frDecoded = jsonDecode(frJson) as Map<String, dynamic>;
    final enDecoded = jsonDecode(enJson) as Map<String, dynamic>;
    _fr = _flatten(frDecoded);
    _en = _flatten(enDecoded);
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

  /// Traduit une clé selon la langue active (fallback : en → fr → clé brute).
  static String tr(String key, [Map<String, String>? params]) {
    final code = LocaleProvider.currentLanguageCode;
    return trForCode(key, code, params);
  }

  /// Traduit une clé si les dictionnaires JSON sont chargés, sinon retourne
  /// [fallback] avec substitution des paramètres `{param}`.
  /// Utile dans les modules testés sans chargement des assets (ex: interpréteur).
  static String trOr(
    String key,
    String fallback, [
    Map<String, String>? params,
  ]) {
    if (_loaded && (_fr.containsKey(key) || _en.containsKey(key))) {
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

  /// Traduit une clé pour un code de langue explicite ('fr' ou 'en').
  static String trForCode(
    String key,
    String langCode, [
    Map<String, String>? params,
  ]) {
    final primary = langCode == 'fr' ? _fr : _en;
    final secondary = langCode == 'fr' ? _en : _fr;
    var text = primary[key] ?? secondary[key] ?? _en[key] ?? _fr[key] ?? key;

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
