import 'dart:io';
import 'package:path/path.dart' as p;
import '../localization/app_l10n.dart';
import '../models/ngenou_extension.dart';

class ExtensionValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;

  const ExtensionValidationResult({
    required this.isValid,
    this.errors = const [],
    this.warnings = const [],
  });

  bool get hasWarnings => warnings.isNotEmpty;
  String get summary => isValid
      ? AppL10n.tr('ext_validator.summary_valid')
      : AppL10n.tr('ext_validator.summary_invalid', {'count': '${errors.length}'});
}

/// Validateur autonome pour certifier qu'une extension respecte le standard Ngenou
class ExtensionValidator {
  static const List<String> supportedTypes = [
    'script_engine',
    'math_tool',
    'interactive_ui',
    'web_microapp',
    'quiz_module',
  ];

  static const List<String> allowedLevels = [
    'primaire',
    'secondaire',
    'superieur',
  ];

  static final RegExp _idRegex = RegExp(r'^[a-z0-9_]{3,32}$');
  static final RegExp _semverRegex = RegExp(r'^\d+\.\d+\.\d+');

  /// Valide le schéma et les métadonnées déclaratives
  static ExtensionValidationResult validate(NgenouExtension ext) {
    final List<String> errors = [];
    final List<String> warnings = [];

    // 1. Identifiant
    if (ext.id.trim().isEmpty) {
      errors.add(AppL10n.tr('ext_validator.missing_id'));
    } else if (!_idRegex.hasMatch(ext.id)) {
      errors.add(AppL10n.tr('ext_validator.invalid_id', {'id': ext.id}));
    }

    // 2. Nom
    if (ext.nom.trim().isEmpty) {
      errors.add(AppL10n.tr('ext_validator.missing_name'));
    } else if (ext.nom.length < 3) {
      warnings.add(AppL10n.tr('ext_validator.short_name'));
    }

    // 3. Auteur
    if (ext.auteur.trim().isEmpty) {
      errors.add(AppL10n.tr('ext_validator.missing_author'));
    }

    // 4. Version
    if (ext.version.trim().isEmpty) {
      errors.add(AppL10n.tr('ext_validator.missing_version'));
    } else if (!_semverRegex.hasMatch(ext.version)) {
      warnings.add(AppL10n.tr('ext_validator.invalid_semver', {'version': ext.version}));
    }

    // 5. Type
    if (!supportedTypes.contains(ext.type)) {
      warnings.add(AppL10n.tr('ext_validator.unstandard_type', {
        'type': ext.type,
        'types': supportedTypes.join(', '),
      }));
    }

    // 6. Niveaux scolaires
    if (ext.niveaux.isEmpty) {
      warnings.add(AppL10n.tr('ext_validator.no_levels'));
    } else {
      for (final lvl in ext.niveaux) {
        if (!allowedLevels.contains(lvl.toLowerCase())) {
          warnings.add(AppL10n.tr('ext_validator.unknown_level', {'level': lvl}));
        }
      }
    }

    return ExtensionValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
    );
  }

  /// Valide l'intégrité des fichiers physiques une fois l'extension installée
  static Future<ExtensionValidationResult> validateInstalledFiles(
    Directory directory,
    NgenouExtension ext,
  ) async {
    final metaResult = validate(ext);
    final List<String> errors = List.from(metaResult.errors);
    final List<String> warnings = List.from(metaResult.warnings);

    if (!await directory.exists()) {
      errors.add(AppL10n.tr('ext_validator.dir_missing'));
      return ExtensionValidationResult(
        isValid: false,
        errors: errors,
        warnings: warnings,
      );
    }

    // Vérifier les fichiers déclarés
    for (final fileName in ext.files) {
      final file = File(p.join(directory.path, fileName));
      if (!await file.exists()) {
        errors.add(AppL10n.tr('ext_validator.file_missing', {'file': fileName}));
      }
    }

    // Vérifier l'entrypoint si présent
    if (ext.entrypoint != null && ext.entrypoint!.isNotEmpty) {
      final entryFile = File(p.join(directory.path, ext.entrypoint!));
      if (!await entryFile.exists()) {
        errors.add(AppL10n.tr('ext_validator.entrypoint_missing', {'entry': ext.entrypoint!}));
      }
    }

    return ExtensionValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
    );
  }
}
