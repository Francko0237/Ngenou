import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ngenou/core/localization/app_l10n.dart';
import 'package:ngenou/core/providers/locale_provider.dart';
import 'package:ngenou/core/utils/schedule_language_detector.dart';
import 'package:ngenou/modules/algorithmique/algo_module.dart';
import 'package:ngenou/modules/micro_ordi/micro_ordi_module_data.dart';
import 'package:ngenou/modules/modules_registry.dart';

void _flattenMap(
  Map<String, dynamic> src,
  String prefix,
  Map<String, dynamic> out,
) {
  src.forEach((key, value) {
    final fullKey = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      _flattenMap(value, fullKey, out);
    } else {
      out[fullKey] = value;
    }
  });
}

void main() {
  final langs = ['fr', 'en', 'es', 'de', 'ar', 'hi', 'pt', 'zh'];
  final rawByLang = <String, String>{};
  final flatByLang = <String, Map<String, dynamic>>{};
  final placeholderRe = RegExp(r'\{[a-zA-Z0-9_]+\}');

  setUpAll(() {
    for (final lang in langs) {
      final raw = File('assets/l10n/$lang.json').readAsStringSync();
      rawByLang[lang] = raw;
      final flat = <String, dynamic>{};
      _flattenMap(jsonDecode(raw) as Map<String, dynamic>, '', flat);
      flatByLang[lang] = flat;
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppL10n.loadFromJsonStrings(
      frJson: rawByLang['fr']!,
      enJson: rawByLang['en']!,
      extraJsons: {
        for (final lang in langs)
          if (lang != 'fr' && lang != 'en') lang: rawByLang[lang]!,
      },
    );
    LocaleProvider.setCurrentLanguageCodeForTest('fr');
  });

  group('JSON localization files (all 8 languages)', () {
    test('are valid JSON with 100% key parity, placeholder parity, and no empty values', () {
      final enFlat = flatByLang['en']!;
      final enKeys = enFlat.keys.toSet();

      for (final lang in langs) {
        final langFlat = flatByLang[lang]!;
        final langKeys = langFlat.keys.toSet();
        final onlyInEn = enKeys.difference(langKeys);
        final onlyInLang = langKeys.difference(enKeys);

        expect(onlyInEn, isEmpty, reason: 'Keys missing from $lang.json: $onlyInEn');
        expect(onlyInLang, isEmpty, reason: 'Extra keys in $lang.json: $onlyInLang');

        for (final entry in langFlat.entries) {
          expect(entry.value, isA<String>(), reason: '$lang key ${entry.key} not String');
          final val = entry.value as String;
          expect(
            val.trim().isNotEmpty,
            isTrue,
            reason: '$lang key ${entry.key} is empty',
          );
          if (lang != 'en') {
            final enPh = placeholderRe
                .allMatches(enFlat[entry.key] as String)
                .map((m) => m.group(0)!)
                .toList()
              ..sort();
            final trPh = placeholderRe
                .allMatches(val)
                .map((m) => m.group(0)!)
                .toList()
              ..sort();
            expect(
              trPh,
              equals(enPh),
              reason: 'Placeholder mismatch in $lang key ${entry.key}',
            );
          }
        }
      }
    });
  });

  group('AppL10n lookup & interpolation', () {
    test('tr / trForCode / trOr work with params and fallback', () {
      AppL10n.loadFromJsonStrings(
        frJson: jsonEncode({
          'demo': {'hello': 'Bonjour {name}', 'plain': 'Salut'},
        }),
        enJson: jsonEncode({
          'demo': {'hello': 'Hello {name}', 'plain': 'Hi'},
        }),
      );

      expect(AppL10n.trForCode('demo.hello', 'fr', {'name': 'Ada'}), 'Bonjour Ada');
      expect(AppL10n.trForCode('demo.hello', 'en', {'name': 'Ada'}), 'Hello Ada');
      expect(AppL10n.trOr('demo.missing', 'Fallback {x}', {'x': '42'}), 'Fallback 42');

      LocaleProvider.setCurrentLanguageCodeForTest('en');
      expect(AppL10n.tr('demo.plain'), 'Hi');

      LocaleProvider.setCurrentLanguageCodeForTest('fr');
      expect(AppL10n.tr('demo.plain'), 'Salut');
    });
  });

  group('LocaleProvider detection, persistence & remote override', () {
    test('first launch detects fr as fr', () async {
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: 'fr',
      );
      expect(provider.languageCode, 'fr');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'fr');
    });

    test('first launch detects en as en', () async {
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: 'en',
      );
      expect(provider.languageCode, 'en');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'en');
    });

    test('first launch detects supported languages (es, ar RTL, zh) and defaults unknown to en', () async {
      final esProvider = await LocaleProvider.create(
        deviceLanguageOverride: 'es',
      );
      expect(esProvider.languageCode, 'es');
      expect(esProvider.isRtl, isFalse);

      SharedPreferences.setMockInitialValues({});
      final arProvider = await LocaleProvider.create(
        deviceLanguageOverride: 'ar',
      );
      expect(arProvider.languageCode, 'ar');
      expect(arProvider.isRtl, isTrue);

      SharedPreferences.setMockInitialValues({});
      final xxProvider = await LocaleProvider.create(
        deviceLanguageOverride: 'xx',
      );
      expect(xxProvider.languageCode, 'en');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'en');
    });

    test('first launch defaults empty language code to en', () async {
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: '',
      );
      expect(provider.languageCode, 'en');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'en');
    });

    test('subsequent launch does NOT re-detect from device locale', () async {
      SharedPreferences.setMockInitialValues({LocaleProvider.prefKey: 'fr'});
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: 'en',
      );
      expect(provider.languageCode, 'fr');
    });

    test('setLanguage updates locale and persists to SharedPreferences', () async {
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: 'fr',
      );
      await provider.setLanguage('en', syncToDb: false);
      expect(provider.languageCode, 'en');
      expect(provider.isEnglish, isTrue);
      expect(provider.followSystem, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'en');
      expect(prefs.getBool(LocaleProvider.followSystemPrefKey), isFalse);
    });

    test('multi-locale detection picks first supported OS locale and tracks changes in auto mode', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = await LocaleProvider.create(
        deviceLocalesOverride: const [
          Locale('nl', 'NL'),
          Locale('de', 'DE'),
          Locale('en', 'US'),
        ],
      );
      expect(provider.languageCode, 'de');
      expect(provider.followSystem, isTrue);

      // System locale changes while following system -> auto-updates
      await provider.handleSystemLocalesChanged(const [Locale('es', 'ES')]);
      expect(provider.languageCode, 'es');

      // Explicit manual override disables following system
      await provider.setLanguage('pt', syncToDb: false);
      expect(provider.followSystem, isFalse);
      expect(provider.languageCode, 'pt');

      await provider.handleSystemLocalesChanged(const [Locale('fr', 'FR')]);
      expect(provider.languageCode, 'pt');

      // Re-enabling followSystem immediately syncs with OS locale
      await provider.setFollowSystem(
        syncToDb: false,
        localesOverride: const [Locale('ar', 'SA')],
      );
      expect(provider.followSystem, isTrue);
      expect(provider.languageCode, 'ar');
      expect(provider.isRtl, isTrue);
    });

    test('applyRemoteLanguage overwrites local for supported codes and ignores invalid', () async {
      SharedPreferences.setMockInitialValues({LocaleProvider.prefKey: 'fr'});
      final provider = await LocaleProvider.create(
        deviceLanguageOverride: 'fr',
      );

      await LocaleProvider.applyRemoteLanguage('xx');
      expect(provider.languageCode, 'fr');

      await LocaleProvider.applyRemoteLanguage('de');
      expect(provider.languageCode, 'de');

      await LocaleProvider.applyRemoteLanguage('en');
      expect(provider.languageCode, 'en');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocaleProvider.prefKey), 'en');
    });
  });

  group('Built-in courses switch FR/EN while preserving exact IDs', () {
    test('ModulesRegistry, AlgoModule, and MicroOrdiModuleData preserve IDs', () {
      LocaleProvider.setCurrentLanguageCodeForTest('fr');
      final frMatieres = ModulesRegistry.matieres;
      final frAlgo = AlgoModule.matiere;
      final frMo = MicroOrdiModuleData.matiere;
      final frAlgoNotionIds = AlgoModule.notions.map((n) => n.id).toList();
      final frMoNotionIds = MicroOrdiModuleData.notions.map((n) => n.id).toList();

      LocaleProvider.setCurrentLanguageCodeForTest('en');
      final enMatieres = ModulesRegistry.matieres;
      final enAlgo = AlgoModule.matiere;
      final enMo = MicroOrdiModuleData.matiere;
      final enAlgoNotionIds = AlgoModule.notions.map((n) => n.id).toList();
      final enMoNotionIds = MicroOrdiModuleData.notions.map((n) => n.id).toList();

      expect(enMatieres.map((m) => m.id).toList(), frMatieres.map((m) => m.id).toList());
      expect(enAlgo.id, 'algo');
      expect(enMo.id, 'micro_ordi');
      expect(enAlgoNotionIds, frAlgoNotionIds);
      expect(enMoNotionIds, frMoNotionIds);
      expect(enAlgo.description, isNot(equals(frAlgo.description)));
      expect(enMo.nom, isNot(equals(frMo.nom)));
    });
  });

  group('Schedule PDF localization & content language detection', () {
    test('all schedule PDF keys return proper EN and FR values', () {
      expect(
        AppL10n.trForCode('schedule_detail.pdf_subtitle', 'en'),
        contains('Study Schedule'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.slots_planned', 'en', {'count': '5'}),
        contains('planned slots'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_total_hours', 'en', {'hours': '14.5'}),
        contains('h planned'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_week', 'en', {'num': '1'}),
        contains('WEEK'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_hour', 'en'),
        'TIME',
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_range', 'en', {'start': '14 Dec', 'end': '20 Dec'}),
        '(14 Dec to 20 Dec)',
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_footer', 'en', {'num': '1', 'total': '2'}),
        'Week 1/2 - Ngenou',
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_generated_on', 'en', {'date': '20 Dec'}),
        contains('Generated on'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_save_dialog_title', 'en'),
        'Save schedule PDF',
      );

      for (final legKey in const [
        'schedule_detail.pdf_leg_study',
        'schedule_detail.pdf_leg_break',
        'schedule_detail.pdf_leg_meal',
        'schedule_detail.pdf_leg_relax',
        'schedule_detail.pdf_leg_sleep',
      ]) {
        final enVal = AppL10n.trForCode(legKey, 'en');
        final frVal = AppL10n.trForCode(legKey, 'fr');
        expect(enVal, isNot(equals(legKey)));
        expect(frVal, isNot(equals(legKey)));
        expect(enVal, isNot(equals(frVal)));
      }

      expect(
        AppL10n.trForCode('schedule_detail.pdf_subtitle', 'fr'),
        contains('Planning'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.slots_planned', 'fr', {'count': '5'}),
        contains('créneaux planifiés'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_total_hours', 'fr', {'hours': '14.5'}),
        contains('h planifiées'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_week', 'fr', {'num': '1'}),
        contains('SEMAINE'),
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_hour', 'fr'),
        'HEURE',
      );
      expect(
        AppL10n.trForCode('schedule_detail.pdf_save_dialog_title', 'fr'),
        "Enregistrer l'emploi du temps PDF",
      );
    });

    test('detectContentLanguage detects EN, FR, and returns null for neutral', () {
      expect(
        detectScheduleContentLanguage(
          'My study schedule',
          const ['Breakfast', 'Dinner', 'Free break', 'Restorative weekend sleep'],
        ),
        'en',
      );
      expect(
        detectScheduleContentLanguage(
          'Mon emploi du temps',
          const ['Petit-déjeuner', 'Révision Maths', 'Sommeil'],
        ),
        'fr',
      );
      expect(
        detectScheduleContentLanguage(
          'Planning 2026',
          const ['Python', 'SQL'],
        ),
        isNull,
      );
    });
  });
}
