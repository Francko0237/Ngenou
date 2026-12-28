// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

/// Script d'automatisation pour la publication dynamique des mises à jour Ngenou
///
/// Usage :
///   dart run tool/publish_release.dart [options]
///
/// Options :
///   --title="Titre de la mise à jour"
///   --notes="Description détaillée des changements"
///   --apk-url="https://..."
///   --windows-url="https://..."
///   --linux-url="https://..."
///   --apk-size="88.5"
///   --windows-size="24.2"
///   --linux-size="25.2"
///   --force                  (force la mise à jour obligatoire sur mobile)
///   --dry-run                (affiche ce qui sera fait sans modifier Supabase)
///   --bump="2.0.1+5002"      (met à jour pubspec.yaml et AppUpdateService avant de publier)
///   --token="..."            (optionnel ; préférer la variable d'environnement PUBLISH_RELEASE_TOKEN)
void main(List<String> args) async {
  print('====================================================');
  print('🚀  NGENOU - PUBLICATION DYNAMIQUE DE NOUVELLE VERSION');
  print('====================================================\n');

  final argMap = <String, String>{};
  bool isForce = false;
  bool isDryRun = false;

  for (final arg in args) {
    if (arg == '--force') {
      isForce = true;
    } else if (arg == '--dry-run') {
      isDryRun = true;
    } else if (arg.startsWith('--')) {
      final parts = arg.substring(2).split('=');
      if (parts.length >= 2) {
        argMap[parts[0]] = parts.sublist(1).join('=');
      }
    }
  }

  // 1. Détection ou mise à jour de la version
  final pubspecFile = File('pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    print('❌ Erreur : pubspec.yaml introuvable dans le répertoire courant.');
    exit(1);
  }

  var pubspecContent = pubspecFile.readAsStringSync();
  final versionRegex = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)', multiLine: true);
  final match = versionRegex.firstMatch(pubspecContent);

  if (match == null) {
    print('❌ Erreur : Impossible de lire la version dans pubspec.yaml.');
    exit(1);
  }

  String versionName = match.group(1)!;
  int versionCode = int.parse(match.group(2)!);

  final bumpArg = argMap['bump'];
  if (bumpArg != null) {
    final bumpParts = bumpArg.split('+');
    if (bumpParts.length == 2) {
      versionName = bumpParts[0];
      versionCode = int.parse(bumpParts[1]);

      pubspecContent = pubspecContent.replaceFirst(
        versionRegex,
        'version: $versionName+$versionCode',
      );
      pubspecFile.writeAsStringSync(pubspecContent);
      print('📦 pubspec.yaml mis à jour : version $versionName+$versionCode');

      // Mettre aussi à jour AppUpdateService.dart
      final updateServiceFile = File('lib/core/services/app_update_service.dart');
      if (updateServiceFile.existsSync()) {
        var serviceContent = updateServiceFile.readAsStringSync();
        serviceContent = serviceContent.replaceFirst(
          RegExp(r"static const String currentVersionName = '[^']+';"),
          "static const String currentVersionName = '$versionName';",
        );
        serviceContent = serviceContent.replaceFirst(
          RegExp(r'static const int currentVersionCode = [0-9]+;'),
          'static const int currentVersionCode = $versionCode;',
        );
        updateServiceFile.writeAsStringSync(serviceContent);
        print('📱 AppUpdateService.dart synchronisé avec la version $versionName ($versionCode)');
      }
    }
  }

  print('📌 Version cible : v$versionName (Code: $versionCode)');

  // 2. Préparation des métadonnées
  final title = argMap['title'] ?? 'Mise à jour Ngenou v$versionName';
  final notes = argMap['notes'] ??
      'Cette mise à jour apporte des améliorations de performance, des corrections de bugs et de nouvelles fonctionnalités.';
  final apkFileName = 'Ngenou-$versionName.apk';
  final apkUrl = argMap['apk-url'] ??
      'https://github.com/Francko0237/Ngenou_Web/releases/download/android/$apkFileName';

  final windowsFileName = 'Ngenou-$versionName-setup.exe';
  final windowsUrl = argMap['windows-url'] ??
      'https://github.com/Francko0237/Ngenou_Web/releases/download/windows/$windowsFileName';

  final linuxFileName = 'Ngenou-$versionName-x86_64.AppImage';
  final linuxUrl = argMap['linux-url'] ??
      'https://github.com/Francko0237/Ngenou_Web/releases/download/linux/$linuxFileName';

  print('📝 Titre : $title');
  print('📄 Notes : $notes');
  print('🔗 URL Android APK  : $apkUrl');
  print('🔗 URL Windows PC   : $windowsUrl');
  print('🔗 URL Linux PC     : $linuxUrl');
  print('⚠️ Mise à jour requise : $isForce');

  // 3. Analyse des captures d'écran (Mise à jour visuelle)
  final screenshotsDir = Directory('assets/screenshots');
  final features = <Map<String, dynamic>>[];

  if (screenshotsDir.existsSync()) {
    // Vérifier si un fichier features.json personnalisé existe
    final customFeaturesFile = File('assets/screenshots/features.json');
    Map<String, Map<String, String>> customFeaturesMap = {};
    if (customFeaturesFile.existsSync()) {
      try {
        final decoded = jsonDecode(customFeaturesFile.readAsStringSync());
        if (decoded is List) {
          for (final item in decoded) {
            final fileName = item['file']?.toString() ?? '';
            if (fileName.isNotEmpty) {
              customFeaturesMap[fileName] = {
                'title': item['title']?.toString() ?? '',
                'body': item['body']?.toString() ?? '',
              };
            }
          }
        }
      } catch (e) {
        print('⚠️ Avertissement : Impossible de lire features.json ($e)');
      }
    }

    final imageExtensions = ['.png', '.jpg', '.jpeg', '.webp'];
    final files = screenshotsDir
        .listSync()
        .whereType<File>()
        .where((f) => imageExtensions.any((ext) => f.path.toLowerCase().endsWith(ext)))
        .toList();

    int order = 0;
    for (final file in files) {
      final fileName = file.uri.pathSegments.last;
      final cdnUrl = 'https://cdn.jsdelivr.net/gh/Francko0237/Ngenou@main/assets/screenshots/$fileName';

      String fTitle = '';
      String fBody = '';

      if (customFeaturesMap.containsKey(fileName)) {
        fTitle = customFeaturesMap[fileName]!['title'] ?? '';
        fBody = customFeaturesMap[fileName]!['body'] ?? '';
      }

      if (fTitle.isEmpty) {
        final nameWithoutExt = fileName.split('.').first.replaceAll(RegExp(r'[_-]'), ' ');
        fTitle = nameWithoutExt[0].toUpperCase() + nameWithoutExt.substring(1);
      }
      if (fBody.isEmpty) {
        fBody = 'Découvrez cette nouvelle amélioration dans la version $versionName.';
      }

      features.add({
        'title': fTitle,
        'body': fBody,
        'image_url': cdnUrl,
        'sort_order': order++,
      });

      print('   🖼️ Capture détectée : $fileName -> $fTitle');
    }
  }

  if (features.isEmpty) {
    print('ℹ️ Aucune capture d\'écran trouvée dans assets/screenshots/. Mise à jour technique.');
    features.add({
      'title': 'Améliorations et optimisations',
      'body': notes,
      'image_url': null,
      'sort_order': 0,
    });
  }

  if (isDryRun) {
    print('\n[DRY RUN] Simulation terminée sans écriture dans Supabase.');
    return;
  }

  // 4. Publication sécurisée via la Edge Function Supabase `publish-release`
  const supabaseUrl = 'https://qfthojymggrpdxfhhzii.supabase.co';
  const functionUrl = '$supabaseUrl/functions/v1/publish-release';

  final publishToken = (argMap['token'] ??
          Platform.environment['PUBLISH_RELEASE_TOKEN'] ??
          '')
      .trim();

  if (publishToken.isEmpty) {
    print('❌ Erreur : token manquant.');
    print('   Définis la variable d\'environnement PUBLISH_RELEASE_TOKEN (ou passe --token=...).');
    print('   Voir supabase/functions/publish-release/DEPLOY.md pour la configuration.');
    exit(1);
  }

  print('\n🌐 Envoi vers la Edge Function publish-release...');

  final httpClient = HttpClient();
  try {
    final payload = <String, dynamic>{
      'version_name': versionName,
      'version_code': versionCode,
      'title': title,
      'notes': notes,
      'apk_url': apkUrl,
      'windows_url': windowsUrl,
      'linux_url': linuxUrl,
      'force_update': isForce,
      'is_published': true,
      'published_at': DateTime.now().toUtc().toIso8601String(),
      'features': features,
    };

    if (argMap.containsKey('apk-size')) payload['apk_size'] = argMap['apk-size'];
    if (argMap.containsKey('windows-size')) payload['windows_size'] = argMap['windows-size'];
    if (argMap.containsKey('linux-size')) payload['linux_size'] = argMap['linux-size'];

    final req = await httpClient.postUrl(Uri.parse(functionUrl));
    req.headers.set('x-publish-token', publishToken);
    req.headers.set('Content-Type', 'application/json');
    req.add(utf8.encode(jsonEncode(payload)));

    final res = await req.close();
    final resBody = await res.transform(utf8.decoder).join();

    if (res.statusCode < 200 || res.statusCode >= 300) {
      print('❌ Erreur Edge Function publish-release (${res.statusCode}): $resBody');
      exit(1);
    }

    final result = jsonDecode(resBody) as Map<String, dynamic>;
    print('✅ Version enregistrée dans app_releases (ID: ${result['release_id']})');
    print('✅ ${result['features_count']} fonctionnalités / captures enregistrées dans release_features.');
  } catch (e) {
    print('❌ Erreur réseau ou Supabase : $e');
    exit(1);
  } finally {
    httpClient.close();
  }

  print('\n🎉 PUBLICATION SUPABASE RÉUSSIE !');
  print('   Le site web Ngenou_Web et les clients Ngenou (Mobile & PC) sont synchronisés en direct.');
  print('\n📦 ÉTAPES GITHUB RELEASES (Francko0237/Ngenou_Web) :');
  print('   -------------------------------------------------');
  print('   Utilise GitHub Actions (.github/workflows/build-release.yml) pour compiler et publier :');
  print('   📱 Android : $apkFileName -> tag "android"');
  print('   💻 Windows : $windowsFileName -> tag "windows"');
  print('   🐧 Linux   : $linuxFileName -> tag "linux"');
  print('');
  print('   🖼️ Pour les captures d\'écran :');
  print('      git add assets/screenshots && git commit -m "feat: captures v$versionName" && git push');
  print('====================================================\n');
}
