import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'dart:ui';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:audio_session/audio_session.dart';
import 'dart:io';

import 'app.dart';
import 'core/providers/locale_provider.dart';
import 'core/providers/theme_provider.dart';
import 'core/providers/progression_provider.dart';
import 'core/providers/custom_courses_provider.dart';
import 'core/providers/projets_provider.dart';
import 'core/providers/schedule_provider.dart';
import 'core/services/schedule_notification_service.dart';
import 'core/services/home_widget_service.dart';
import 'core/database/database_helper.dart';
import 'core/providers/defis_provider.dart';
import 'core/providers/fichiers_provider.dart';

import 'core/services/supabase_credentials.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/sync_service.dart';
import 'core/services/extensions_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/offline_message_queue_service.dart';
import 'core/services/presence_service.dart';
import 'core/services/push_notification_service.dart';
import 'core/services/social_unread_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Optimisation du cache mémoire des images (adapté desktop vs mobile)
  final isDesktopPlatform =
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  PaintingBinding.instance.imageCache.maximumSize = isDesktopPlatform ? 180 : 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      (isDesktopPlatform ? 120 : 75) << 20;

  // ── Gestionnaire global d'erreurs Flutter ─────────────────────────────────
  // Capture les erreurs non gérées du framework (widgets, rendu, etc.)
  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('🚨 [FlutterError] ${details.exceptionAsString()}');
    debugPrint(details.stack.toString());
    // TODO: Envoyer à Crashlytics/Sentry en production si besoin
  };

  // Capture les erreurs asynchrones non gérées (Dart isolate principal)
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('🚨 [PlatformDispatcher] $error');
    debugPrint(stack.toString());
    // TODO: Envoyer à Crashlytics/Sentry en production si besoin
    return true; // true = erreur considérée comme gérée
  };

  await SupabaseCredentials.init();

  // Initialiser SQLite FFI sur Desktop AVANT tout accès à DatabaseHelper
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // ── Réinitialisation unique des badges (migration silencieuse supprimée) ──
  // Efface les badges qui ont été marqués silencieusement par l'ancienne
  // logique de migration. Ils seront re-débloqués correctement avec popup
  // la prochaine fois que l'utilisateur effectuera l'action correspondante.
  final prefs = await SharedPreferences.getInstance();
  await AuthService.warmUpCache(); // cache synchrone pour cachedRole / cachedSchoolLevel
  final badgeResetDone = prefs.getBool('badge_reset_v2') ?? false;
  if (!badgeResetDone) {
    try {
      final db = DatabaseHelper.instance;
      final sqlDb = await db.database;
      await sqlDb.delete('badges');
    } catch (e) {
      debugPrint('Badge reset error (non-fatal): $e');
    }
    await prefs.setBool('badge_reset_v2', true);
    await prefs.remove('badge_migration_v1'); // nettoyage ancienne clé
  }
  await HomeWidgetService.instance.init();

  // Démarrer la synchronisation périodique (toutes les 2 minutes quand connecté)
  // + première sync rapide 30s après le démarrage
  SyncService.instance.startPeriodicSync(intervalMinutes: 2);

  // Init des notifications avec timeout de sécurité — ne bloque jamais le démarrage
  try {
    await ScheduleNotificationService.init().timeout(
      const Duration(seconds: 8),
    );
  } catch (e) {
    debugPrint('ScheduleNotificationService.init error (non-fatal): $e');
  }

  // Init des push notifications FCM (Android uniquement — non bloquant)
  if (Platform.isAndroid) {
    Future.microtask(() async {
      await PushNotificationService.instance.init();
    });
  }

  if (Platform.isAndroid) {
    // Les demandes de permissions (notifications, alarmes, plein écran)
    // sont désormais présentées après connexion avec explication claire.
    // Replanifie les alarmes en arrière-plan sans bloquer le démarrage.
    Future.microtask(() async {
      try {
        final db = DatabaseHelper.instance;
        final pending = await db.getAllPendingTasks();
        await ScheduleNotificationService.rescheduleAll(pending);
      } catch (e) {
        debugPrint('rescheduleAll error (non-fatal): $e');
      }
    });
  }

  // Configure audio session for alarm playback (required for audioplayers)
  // Usage.alarm ensures Android does not duck or block the sound even in DND mode.
  if (Platform.isAndroid || Platform.isIOS) {
    final session = await AudioSession.instance;
    await session.configure(
      const AudioSessionConfiguration(
        androidAudioAttributes: AndroidAudioAttributes(
          contentType: AndroidAudioContentType.sonification,
          usage: AndroidAudioUsage.alarm,
        ),
        androidAudioFocusGainType:
            AndroidAudioFocusGainType.gainTransientMayDuck,
        androidWillPauseWhenDucked: false,
      ),
    );
  }

  // Desktop configuration for focus mode window size
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
    WindowOptions windowOptions = const WindowOptions(
      size: Size(1280, 800),
      center: true,
      title: "Ngenou",
    );

    // Set native window icon (Windows utilise directement IDI_APP_ICON multi-résolutions)
    if (Platform.isLinux) {
      await windowManager.setIcon('assets/images/desktop_app_icon.png');
    }

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Initialiser la langue (détection unique au premier lancement)
  final localeProvider = await LocaleProvider.create();

  // Synchronisation silencieuse de la langue et présence en ligne si déjà connecté
  if (AuthService.isAuthenticated) {
    Future.microtask(() {
      AuthService.syncLanguageAfterSignIn();
      PresenceService.instance.start();
      SocialUnreadService.instance.start();
      OfflineMessageQueueService.instance.init();
    });
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: localeProvider),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => ProgressionProvider()),
        ChangeNotifierProvider(create: (_) => CustomCoursesProvider()),
        ChangeNotifierProvider(create: (_) => ProjetsProvider()),
        ChangeNotifierProvider(create: (_) => ScheduleProvider()),
        ChangeNotifierProvider(create: (_) => DefisProvider()),
        ChangeNotifierProvider(create: (_) => FichiersProvider()),
        ChangeNotifierProvider(create: (_) => ConnectivityService()),
        ChangeNotifierProvider.value(value: SyncService.instance),
        ChangeNotifierProvider.value(value: ExtensionsService.instance),
        ChangeNotifierProvider.value(value: PresenceService.instance),
        ChangeNotifierProvider.value(value: SocialUnreadService.instance),
      ],
      child: const NgenouApp(),
    ),
  );
}
