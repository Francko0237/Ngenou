import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../widgets/update_dialog.dart';
import 'app_flow_service.dart';
import 'schedule_notification_service.dart';
import 'smart_cache.dart';

/// Modèle unifié d'une mise à jour publiée (aligné avec `Ngenou_Web`).
class AppReleaseInfo {
  final String id;
  final int versionCode;
  final String versionName;
  final String title;
  final String notes;
  final String apkUrl;
  final String windowsUrl;
  final String linuxUrl;
  final String apkSize;
  final String windowsSize;
  final String linuxSize;
  final String apkSha256;
  final String windowsSha256;
  final String linuxSha256;
  final bool forceUpdate;
  final DateTime? publishedAt;
  final List<Map<String, String>> features;

  const AppReleaseInfo({
    required this.id,
    required this.versionCode,
    required this.versionName,
    required this.title,
    required this.notes,
    this.apkUrl = '',
    this.windowsUrl = '',
    this.linuxUrl = '',
    this.apkSize = '',
    this.windowsSize = '',
    this.linuxSize = '',
    this.apkSha256 = '',
    this.windowsSha256 = '',
    this.linuxSha256 = '',
    this.forceUpdate = false,
    this.publishedAt,
    this.features = const [],
  });

  String get displayVersion =>
      versionName.trim().isNotEmpty ? versionName.trim() : 'v$versionCode';

  String get releaseKey => '${versionCode}_${versionName.trim()}';

  factory AppReleaseInfo.fromSupabase(Map<String, dynamic> row) {
    final rawFeatures = row['release_features'] as List? ?? [];
    final sorted = rawFeatures
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
      ..sort(
        (a, b) => ((a['sort_order'] as num?)?.toInt() ?? 0).compareTo(
          (b['sort_order'] as num?)?.toInt() ?? 0,
        ),
      );

    final features = sorted.map<Map<String, String>>((f) {
      return {
        'title': f['title']?.toString() ?? '',
        'body': (f['body'] ?? f['description'] ?? '').toString(),
        'image_url': f['image_url']?.toString() ?? '',
      };
    }).toList();

    return AppReleaseInfo(
      id: row['id']?.toString() ?? '',
      versionCode: (row['version_code'] as num?)?.toInt() ?? 0,
      versionName: (row['version_name'] as String?)?.trim() ?? '',
      title: (row['title'] as String?)?.trim() ?? '',
      notes: (row['notes'] as String?)?.trim() ?? '',
      apkUrl: (row['apk_url'] as String?)?.trim() ?? '',
      windowsUrl: (row['windows_url'] as String?)?.trim() ?? '',
      linuxUrl: (row['linux_url'] as String?)?.trim() ?? '',
      apkSize: (row['apk_size'] as String?)?.trim() ?? '',
      windowsSize: (row['windows_size'] as String?)?.trim() ?? '',
      linuxSize: (row['linux_size'] as String?)?.trim() ?? '',
      apkSha256: (row['apk_sha256'] as String?)?.trim() ?? '',
      windowsSha256: (row['windows_sha256'] as String?)?.trim() ?? '',
      linuxSha256: (row['linux_sha256'] as String?)?.trim() ?? '',
      forceUpdate: (row['force_update'] as bool?) ?? false,
      publishedAt: row['published_at'] != null
          ? DateTime.tryParse(row['published_at'].toString())
          : null,
      features: features,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'version_code': versionCode,
    'version_name': versionName,
    'title': title,
    'notes': notes,
    'apk_url': apkUrl,
    'windows_url': windowsUrl,
    'linux_url': linuxUrl,
    'apk_size': apkSize,
    'windows_size': windowsSize,
    'linux_size': linuxSize,
    'apk_sha256': apkSha256,
    'windows_sha256': windowsSha256,
    'linux_sha256': linuxSha256,
    'force_update': forceUpdate,
    'published_at': publishedAt?.toIso8601String(),
    'release_features': features
        .asMap()
        .entries
        .map(
          (e) => {
            'title': e.value['title'] ?? '',
            'body': e.value['body'] ?? '',
            'image_url': e.value['image_url'] ?? '',
            'sort_order': e.key,
          },
        )
        .toList(),
  };
}

/// Relation entre une release distante et la version installée localement.
enum ReleaseRelation { newer, current, older }

/// Service centralisé de vérification et de gestion des mises à jour dynamiques.
class AppUpdateService {
  static const String _kLastCheckKey = 'ngenou_last_update_check_timestamp';
  static const String cachedLatestUpdateKey =
      'ngenou_cached_latest_update_v1';
  static const String _kSeenTsPrefix = 'ngenou_seen_update_ts_';
  static const String _kPushedSysPrefix = 'ngenou_pushed_sys_update_';

  /// Domaine officiel du site Ngenou et page de téléchargement Nouveautés.
  static const String siteBaseUrl = 'https://www.ngenou.top';
  static const String nouveautesUrl = 'https://www.ngenou.top/nouveautes';

  /// Version actuelle de l'application (synchronisée avec `pubspec.yaml`).
  static const String currentVersionName = '2.4.0';
  static const int currentVersionCode = 5006;

  /// Compare deux chaînes sémantiques `major.minor.patch` (en ignorant `v` et `+build`).
  /// Retourne > 0 si [a] > [b], < 0 si [a] < [b], 0 si égales, null si non-semver.
  static int? _compareSemver(String a, String b) {
    List<int>? parse(String raw) {
      var clean = raw.trim();
      if (clean.isEmpty) return null;
      if (clean.startsWith('v') || clean.startsWith('V')) {
        clean = clean.substring(1).trim();
      }
      clean = clean.split('+').first.split('-').first.trim();
      final parts = clean.split('.');
      if (parts.isEmpty) return null;
      final nums = <int>[];
      for (final p in parts) {
        final v = int.tryParse(p);
        if (v == null) return null;
        nums.add(v);
      }
      while (nums.length < 3) {
        nums.add(0);
      }
      return nums.take(3).toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    if (pa == null || pb == null) return null;
    for (var i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  /// Compare une release distante avec la version installée (ou celle passée en paramètre).
  static ReleaseRelation compareWithInstalled({
    required int remoteCode,
    required String remoteVersionName,
    String? installedVersionName,
    int? installedVersionCode,
  }) {
    final localName = installedVersionName ?? currentVersionName;
    final localCode = installedVersionCode ?? currentVersionCode;
    final cmp = _compareSemver(remoteVersionName, localName);
    if (cmp != null) {
      if (cmp > 0) return ReleaseRelation.newer;
      if (cmp < 0) return ReleaseRelation.older;
      if (remoteCode > localCode) return ReleaseRelation.newer;
      if (remoteCode < localCode) return ReleaseRelation.older;
      return ReleaseRelation.current;
    }
    if (remoteCode > localCode) return ReleaseRelation.newer;
    if (remoteCode < localCode) return ReleaseRelation.older;
    return ReleaseRelation.current;
  }

  /// Indique si une release distante est réellement plus récente que la version locale.
  /// Évite les faux positifs d'anciennes versions démo (ex: `1.1.0` / code `11` vs `1.1.2` / code `1`).
  static bool isReleaseNewer({
    required int remoteCode,
    required String remoteVersionName,
  }) =>
      compareWithInstalled(
        remoteCode: remoteCode,
        remoteVersionName: remoteVersionName,
      ) ==
      ReleaseRelation.newer;

  static int _compareReleasesDesc(AppReleaseInfo a, AppReleaseInfo b) {
    final cmp = _compareSemver(b.versionName, a.versionName);
    if (cmp != null && cmp != 0) return cmp;
    return b.versionCode.compareTo(a.versionCode);
  }

  /// Récupère la dernière release publiée en cache disque si elle est toujours plus récente.
  static Future<AppReleaseInfo?> getCachedLatestUpdate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cachedLatestUpdateKey);
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final info = AppReleaseInfo.fromSupabase(map);
      if (!isReleaseNewer(
        remoteCode: info.versionCode,
        remoteVersionName: info.versionName,
      )) {
        return null;
      }
      return info;
    } catch (_) {
      return null;
    }
  }

  /// Retourne (et initialise au besoin) la date locale de première détection d'une release.
  static DateTime getOrInitSeenAt(
    SharedPreferences prefs,
    AppReleaseInfo release,
  ) {
    final key = '$_kSeenTsPrefix${release.releaseKey}';
    final existing = prefs.getInt(key);
    if (existing != null) {
      return DateTime.fromMillisecondsSinceEpoch(existing);
    }
    final ts = release.publishedAt ?? DateTime.now();
    prefs.setInt(key, ts.millisecondsSinceEpoch);
    return ts;
  }

  /// Récupère depuis Supabase la release la plus récente publiée si elle est plus récente que la locale.
  static Future<AppReleaseInfo?> fetchLatestUpdate({
    bool forceRefresh = false,
  }) async {
    return SmartCache.instance.getOrFetch<AppReleaseInfo?>(
      key: 'app_update:latest',
      freshTtl: const Duration(minutes: 2),
      staleTtl: const Duration(minutes: 15),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final client = Supabase.instance.client;
        final response = await client
            .from('app_releases')
            .select('*, release_features(*)')
            .eq('is_published', true)
            .order('version_code', ascending: false)
            .limit(10)
            .timeout(const Duration(seconds: 6));

        final rows = (response as List)
            .whereType<Map>()
            .map((e) => AppReleaseInfo.fromSupabase(Map<String, dynamic>.from(e)))
            .toList();

        final prefs = await SharedPreferences.getInstance();
        if (rows.isEmpty) {
          await prefs.remove(cachedLatestUpdateKey);
          return null;
        }

        rows.sort(_compareReleasesDesc);
        final latest = rows.first;

        if (!isReleaseNewer(
          remoteCode: latest.versionCode,
          remoteVersionName: latest.versionName,
        )) {
          await prefs.remove(cachedLatestUpdateKey);
          return null;
        }

        await prefs.setString(
          cachedLatestUpdateKey,
          jsonEncode(latest.toJson()),
        );
        getOrInitSeenAt(prefs, latest);
        return latest;
      },
    );
  }

  /// Récupère une release spécifique par son UUID Supabase (y compris si déjà installée),
  /// afin que les notifications persistantes `app_update` ouvrent toujours leur fiche complète.
  static Future<AppReleaseInfo?> fetchReleaseById(String releaseId) async {
    final cleanId = releaseId.trim();
    if (cleanId.isEmpty) return null;
    try {
      return await SmartCache.instance.getOrFetch<AppReleaseInfo?>(
        key: 'app_update:by_id:$cleanId',
        freshTtl: const Duration(minutes: 5),
        staleTtl: const Duration(minutes: 30),
        fetcher: () async {
          final response = await Supabase.instance.client
              .from('app_releases')
              .select('*, release_features(*)')
              .eq('id', cleanId)
              .maybeSingle()
              .timeout(const Duration(seconds: 6));
          if (response == null) return null;
          return AppReleaseInfo.fromSupabase(
            Map<String, dynamic>.from(response),
          );
        },
      );
    } catch (_) {
      return null;
    }
  }

  /// Ouvre la page officielle des Nouveautés (`https://www.ngenou.top/nouveautes`).
  static Future<bool> openNouveautesPage() async {
    final uri = Uri.parse(nouveautesUrl);
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Erreur ouverture page nouveautés : $e');
      return false;
    }
  }

  /// Affiche la boîte de dialogue de mise à jour pour une release donnée.
  static Future<void> showUpdateDialog(
    BuildContext context,
    AppReleaseInfo release,
  ) async {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: !release.forceUpdate,
      builder: (_) => UpdateDialog(
        versionName: release.displayVersion,
        versionCode: release.versionCode,
        title: release.title,
        notes: release.notes,
        apkUrl: release.apkUrl,
        windowsUrl: release.windowsUrl,
        linuxUrl: release.linuxUrl,
        apkSize: release.apkSize,
        windowsSize: release.windowsSize,
        linuxSize: release.linuxSize,
        apkSha256: release.apkSha256,
        windowsSha256: release.windowsSha256,
        linuxSha256: release.linuxSha256,
        forceUpdate: release.forceUpdate,
        features: release.features,
      ),
    );
  }

  /// Vérification silencieuse au lancement de l'application :
  /// - Met toujours à jour le cache & le badge de notifications en cas de nouvelle version.
  /// - Déclenche une notification système locale unique par version.
  /// - Ouvre le dialogue au maximum 1 fois par 24h (ou immédiatement si `forceUpdate`).
  static Future<void> checkOnStartup(BuildContext context) async {
    try {
      final release = await fetchLatestUpdate();
      if (release == null) return;

      // Rafraîchit immédiatement le compteur de la cloche sur l'accueil.
      SmartCache.instance.invalidatePrefix('notifs:');
      AppFlowService.notifySocialDataChanged();

      final prefs = await SharedPreferences.getInstance();

      // Notification système locale ponctuelle (1 seule fois par version).
      final pushedKey = '$_kPushedSysPrefix${release.releaseKey}';
      if (!(prefs.getBool(pushedKey) ?? false)) {
        await prefs.setBool(pushedKey, true);
        await ScheduleNotificationService.showAppUpdateNotification(
          versionName: release.displayVersion,
          releaseTitle: release.title,
        );
      }

      // Dialogue au démarrage : 1 fois toutes les 24h sauf si forceUpdate.
      final lastCheckMs = prefs.getInt(_kLastCheckKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      const oneDayMs = 24 * 60 * 60 * 1000;
      if (!release.forceUpdate && nowMs - lastCheckMs < oneDayMs) {
        return;
      }

      await prefs.setInt(_kLastCheckKey, nowMs);
      if (!context.mounted) return;
      await showUpdateDialog(context, release);
    } catch (e) {
      debugPrint('Silent update check skipped: $e');
    }
  }

  /// Vérifie si une nouvelle version est publiée sur Supabase.
  /// [isManual] : Si true (appelé depuis la page Paramètres), force le rafraîchissement et affiche un feedback.
  static Future<void> checkForUpdate(
    BuildContext context, {
    bool isManual = false,
  }) async {
    try {
      final release = await fetchLatestUpdate(forceRefresh: isManual);
      if (release != null) {
        SmartCache.instance.invalidatePrefix('notifs:');
        AppFlowService.notifySocialDataChanged();
        if (!context.mounted) return;
        await showUpdateDialog(context, release);
      } else {
        if (isManual && context.mounted) {
          _showFeedback(
            context,
            AppL10n.tr('services.update_up_to_date', {
              'version': currentVersionName,
            }),
            isSuccess: true,
          );
        }
      }
    } catch (e) {
      debugPrint('Update check error: $e');
      if (isManual && context.mounted) {
        _showFeedback(
          context,
          AppL10n.tr('services.update_check_failed'),
          isSuccess: false,
        );
      }
    }
  }

  static void _showFeedback(
    BuildContext context,
    String message, {
    required bool isSuccess,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final c = context.colors;

    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isSuccess
                  ? Icons.check_circle_rounded
                  : Icons.info_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: isSuccess ? c.success : c.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }
}
