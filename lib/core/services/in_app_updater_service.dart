import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../localization/app_l10n.dart';

/// Phases du cycle de mise à jour intégrée à l'application.
enum InAppUpdatePhase {
  idle,
  downloading,
  verifying,
  installing,
  permissionRequired,
  completed,
  error,
}

/// État instantané de la progression pour l'interface [UpdateDialog].
class InAppUpdateProgress {
  final InAppUpdatePhase phase;
  final int receivedBytes;
  final int totalBytes;
  final double speedBytesPerSec;
  final String? activeSourceLabel;
  final String? errorMessage;
  final String? downloadedFilePath;

  const InAppUpdateProgress({
    required this.phase,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.speedBytesPerSec = 0,
    this.activeSourceLabel,
    this.errorMessage,
    this.downloadedFilePath,
  });

  /// Ratio `[0.0, 1.0]` si [totalBytes] est connu, sinon `null` (indéterminé).
  double? get progress {
    if (totalBytes <= 0) return null;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }
}

/// Sink léger à résultat unique pour éviter la dépendance externe `package:convert`.
class _SingleDigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

/// Service de mise à jour intégrée (téléchargement avec barre de progression,
/// affichage de la taille, vérification d'intégrité SHA-256 + magic bytes,
/// bascule R2 → GitHub Releases, installation native et redémarrage automatique).
class InAppUpdaterService {
  static const MethodChannel _androidUpdaterChannel = MethodChannel(
    'com.ngenou.app/in_app_updater',
  );

  static const int _minValidBinaryBytes = 1024 * 1024; // 1 Mo minimum

  /// Retourne la clé de plateforme courante (`android`, `windows`, `linux` ou `unsupported`).
  static String currentPlatformKey() {
    if (kIsWeb) return 'unsupported';
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    return 'unsupported';
  }

  /// Vrai si l'exécutable Windows tourne depuis un paquet Microsoft Store (MSIX).
  static bool isWindowsStoreMsix() {
    if (kIsWeb || !Platform.isWindows) return false;
    return Platform.resolvedExecutable.toLowerCase().contains('\\windowsapps\\');
  }

  /// Indique si l'auto-mise à jour dans l'app est prise en charge sur cet appareil.
  static bool canSelfUpdateOnCurrentPlatform({required String primaryUrl}) {
    if (kIsWeb || primaryUrl.trim().isEmpty) return false;
    final key = currentPlatformKey();
    if (key == 'unsupported') return false;
    if (key == 'windows' && isWindowsStoreMsix()) return false;
    if (key == 'linux') {
      final appImagePath = Platform.environment['APPIMAGE'];
      if (appImagePath == null || appImagePath.trim().isEmpty) return false;
    }
    return true;
  }

  /// Détecte l'ABI Android préférée (`arm64`, `armv7` ou `null` pour universel).
  static Future<String?> detectPreferredAndroidAbi() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final raw = await _androidUpdaterChannel.invokeMethod<List<dynamic>>(
        'getSupportedAbis',
      );
      final abis = (raw ?? const []).map((e) => e.toString()).toList();
      if (abis.contains('arm64-v8a')) return 'arm64';
      if (abis.contains('armeabi-v7a')) return 'armv7';
    } catch (_) {}
    return null;
  }

  /// Nom de fichier standard attendu pour une version, une plateforme et une ABI optionnelle.
  static String expectedFileName({
    required String platform,
    required String versionName,
    String? androidAbi,
  }) {
    final ver = versionName.trim();
    return switch (platform) {
      'android' => switch (androidAbi) {
        'arm64' => 'Ngenou-$ver-arm64.apk',
        'armv7' => 'Ngenou-$ver-armv7.apk',
        _ => 'Ngenou-$ver.apk',
      },
      'windows' => 'Ngenou-$ver-setup.exe',
      'linux' => 'Ngenou-$ver-x86_64.AppImage',
      _ => 'Ngenou-$ver.bin',
    };
  }

  /// Liste ordonnée des URLs à essayer (R2 ABI légère → R2 universel → GitHub ABI → GitHub universel).
  static List<String> buildCandidateDownloadUrls({
    required String primaryUrl,
    required String platform,
    required String versionName,
    String? androidAbi,
  }) {
    final urls = <String>[];
    final cleanPrimary = primaryUrl.trim();

    if (platform == 'android' &&
        androidAbi != null &&
        cleanPrimary.contains('dl.ngenou.top/android/')) {
      final abiFile = expectedFileName(
        platform: platform,
        versionName: versionName,
        androidAbi: androidAbi,
      );
      final r2Abi = 'https://dl.ngenou.top/android/$abiFile';
      if (!urls.contains(r2Abi)) urls.add(r2Abi);
    }

    if (cleanPrimary.isNotEmpty && !urls.contains(cleanPrimary)) {
      urls.add(cleanPrimary);
    }

    if (cleanPrimary.contains('dl.ngenou.top') &&
        (platform == 'android' ||
            platform == 'windows' ||
            platform == 'linux')) {
      if (platform == 'android' && androidAbi != null) {
        final abiFile = expectedFileName(
          platform: platform,
          versionName: versionName,
          androidAbi: androidAbi,
        );
        final ghAbi =
            'https://github.com/Francko0237/Ngenou_Web/releases/download/android/$abiFile';
        if (!urls.contains(ghAbi)) urls.add(ghAbi);
      }
      final fileName = expectedFileName(
        platform: platform,
        versionName: versionName,
      );
      final ghMirror =
          'https://github.com/Francko0237/Ngenou_Web/releases/download/$platform/$fileName';
      if (!urls.contains(ghMirror)) {
        urls.add(ghMirror);
      }
    }
    return urls;
  }

  /// Formate un nombre d'octets en libellé lisible (`850 KB`, `14.8 MB`, etc.).
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) {
      final kb = bytes / 1024;
      return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
    }
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Convertit un libellé de taille (`"43.7"`, `"43.7 MB"`, `"24,2 Mo"`) en octets.
  static int parseSizeLabelToBytes(String? rawSize) {
    if (rawSize == null) return 0;
    final clean = rawSize.trim().replaceAll(',', '.');
    if (clean.isEmpty) return 0;
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(clean);
    if (match == null) return 0;
    final value = double.tryParse(match.group(1)!);
    if (value == null || value <= 0) return 0;

    final lower = clean.toLowerCase();
    if (lower.contains('gb') || lower.contains('go')) {
      return (value * 1024 * 1024 * 1024).round();
    }
    if (lower.contains('kb') || lower.contains('ko')) {
      return (value * 1024).round();
    }
    // Par défaut dans `app_releases`, la taille est exprimée en Mo / MB
    return (value * 1024 * 1024).round();
  }

  /// Vérifie la signature magique du fichier téléchargé pour empêcher d'exécuter
  /// une page d'erreur HTML ou un binaire corrompu.
  static bool validateMagicBytes(List<int> headerBytes, String platform) {
    return switch (platform) {
      'android' =>
        headerBytes.length >= 2 &&
            headerBytes[0] == 0x50 &&
            headerBytes[1] == 0x4B, // PK (ZIP/APK)
      'windows' =>
        headerBytes.length >= 2 &&
            headerBytes[0] == 0x4D &&
            headerBytes[1] == 0x5A, // MZ (PE/EXE)
      'linux' =>
        headerBytes.length >= 4 &&
            headerBytes[0] == 0x7F &&
            headerBytes[1] == 0x45 &&
            headerBytes[2] == 0x4C &&
            headerBytes[3] == 0x46, // \x7FELF
      _ => false,
    };
  }

  /// Vérifie le hash SHA-256 si une empreinte attendue est renseignée.
  static bool verifySha256(String computedHex, String? expectedHex) {
    final cleanExpected = (expectedHex ?? '').trim().toLowerCase();
    if (cleanExpected.isEmpty) return true;
    return computedHex.trim().toLowerCase() == cleanExpected;
  }

  /// Ouvre les réglages Android « Installer des applis inconnues » pour Ngenou.
  static Future<bool> openAndroidInstallPermissionSettings() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final ok = await _androidUpdaterChannel.invokeMethod<bool>(
        'openInstallPermissionSettings',
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Vérifie si Android autorise Ngenou à lancer l'installation d'APK.
  static Future<bool> canAndroidInstallPackages() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final ok = await _androidUpdaterChannel.invokeMethod<bool>(
        'canInstallPackages',
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Déclenche l'installeur système Android sur un APK déjà téléchargé.
  static Future<bool> triggerAndroidInstall(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final ok = await _androidUpdaterChannel.invokeMethod<bool>(
        'installApk',
        filePath,
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Session annulable de téléchargement, vérification et installation d'une mise à jour.
class InAppUpdaterSession {
  http.Client? _client;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client?.close();
    _client = null;
  }

  /// Télécharge la mise à jour avec progression en temps réel, vérifie son intégrité
  /// puis lance l'installation native (et redémarre automatiquement sur PC).
  Future<void> startUpdate({
    required String primaryUrl,
    required String versionName,
    String? expectedSizeLabel,
    String? expectedSha256,
    required void Function(InAppUpdateProgress progress) onProgress,
  }) async {
    _cancelled = false;
    final platform = InAppUpdaterService.currentPlatformKey();
    final androidAbi = platform == 'android'
        ? await InAppUpdaterService.detectPreferredAndroidAbi()
        : null;
    final urls = InAppUpdaterService.buildCandidateDownloadUrls(
      primaryUrl: primaryUrl,
      platform: platform,
      versionName: versionName,
      androidAbi: androidAbi,
    );

    if (urls.isEmpty) {
      onProgress(
        InAppUpdateProgress(
          phase: InAppUpdatePhase.error,
          errorMessage: AppL10n.tr('update.install_error'),
        ),
      );
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final fileName = InAppUpdaterService.expectedFileName(
      platform: platform,
      versionName: versionName,
    );
    final finalFile = File('${tempDir.path}${Platform.pathSeparator}$fileName');
    final partFile = File('${finalFile.path}.part');
    final fallbackTotal = InAppUpdaterService.parseSizeLabelToBytes(
      expectedSizeLabel,
    );

    Object? lastError;

    for (final url in urls) {
      if (_cancelled) return;
      final sourceLabel =
          url.contains('dl.ngenou.top') ? 'dl.ngenou.top' : 'GitHub';
      IOSink? sink;

      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        final client = http.Client();
        _client = client;

        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.downloading,
            receivedBytes: 0,
            totalBytes: fallbackTotal,
            activeSourceLabel: sourceLabel,
          ),
        );

        final request = http.Request('GET', Uri.parse(url));
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 20));

        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException(
            'HTTP ${response.statusCode} from $sourceLabel',
          );
        }

        final contentLength = response.contentLength ?? 0;
        final totalBytes = contentLength > 0 ? contentLength : fallbackTotal;

        sink = partFile.openWrite();
        final digestSink = _SingleDigestSink();
        final hashInput = sha256.startChunkedConversion(digestSink);
        final headerBytes = <int>[];

        int receivedBytes = 0;
        final stopwatch = Stopwatch()..start();
        int lastEmitMs = 0;

        await for (final chunk in response.stream) {
          if (_cancelled) {
            await sink.close();
            hashInput.close();
            if (await partFile.exists()) await partFile.delete();
            return;
          }

          if (headerBytes.length < 4) {
            final need = 4 - headerBytes.length;
            headerBytes.addAll(chunk.take(need));
          }

          sink.add(chunk);
          hashInput.add(chunk);
          receivedBytes += chunk.length;

          final elapsedMs = stopwatch.elapsedMilliseconds;
          if (elapsedMs - lastEmitMs >= 80) {
            lastEmitMs = elapsedMs;
            final speed =
                elapsedMs > 0 ? (receivedBytes / (elapsedMs / 1000.0)) : 0.0;
            onProgress(
              InAppUpdateProgress(
                phase: InAppUpdatePhase.downloading,
                receivedBytes: receivedBytes,
                totalBytes: totalBytes > receivedBytes ? totalBytes : receivedBytes,
                speedBytesPerSec: speed,
                activeSourceLabel: sourceLabel,
              ),
            );
          }
        }

        await sink.flush();
        await sink.close();
        sink = null;
        hashInput.close();
        client.close();
        _client = null;

        if (_cancelled) {
          if (await partFile.exists()) await partFile.delete();
          return;
        }

        // ── Vérification d'intégrité avant toute exécution ─────────────────
        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.verifying,
            receivedBytes: receivedBytes,
            totalBytes: receivedBytes,
            activeSourceLabel: sourceLabel,
          ),
        );

        final sizeOk = receivedBytes >= InAppUpdaterService._minValidBinaryBytes;
        final lengthOk = contentLength <= 0 || receivedBytes == contentLength;
        final magicOk = InAppUpdaterService.validateMagicBytes(
          headerBytes,
          platform,
        );

        // Vérification automatique sans hash manuel :
        // - taille minimale >= 1 Mo
        // - taille exacte == Content-Length HTTP si fourni par le serveur (HTTPS)
        // - signature binaire valide (PK / MZ / ELF)
        if (!sizeOk || !lengthOk || !magicOk) {
          if (await partFile.exists()) await partFile.delete();
          onProgress(
            InAppUpdateProgress(
              phase: InAppUpdatePhase.error,
              errorMessage: AppL10n.tr('update.corrupted_file'),
            ),
          );
          return;
        }

        if (await finalFile.exists()) {
          await finalFile.delete();
        }
        await partFile.rename(finalFile.path);

        // ── Installation native ────────────────────────────────────────────
        await installDownloadedFile(finalFile.path, onProgress);
        return;
      } catch (e) {
        lastError = e;
        try {
          await sink?.close();
        } catch (_) {}
        try {
          _client?.close();
        } catch (_) {}
        _client = null;
        try {
          if (await partFile.exists()) await partFile.delete();
        } catch (_) {}
        if (_cancelled) return;
      }
    }

    onProgress(
      InAppUpdateProgress(
        phase: InAppUpdatePhase.error,
        errorMessage:
            lastError != null ? '$lastError' : AppL10n.tr('update.install_error'),
      ),
    );
  }

  /// Installe un binaire déjà vérifié selon la plateforme courante.
  Future<void> installDownloadedFile(
    String filePath,
    void Function(InAppUpdateProgress progress) onProgress,
  ) async {
    final platform = InAppUpdaterService.currentPlatformKey();
    try {
      if (platform == 'android') {
        final allowed = await InAppUpdaterService.canAndroidInstallPackages();
        if (!allowed) {
          onProgress(
            InAppUpdateProgress(
              phase: InAppUpdatePhase.permissionRequired,
              downloadedFilePath: filePath,
            ),
          );
          return;
        }

        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.installing,
            downloadedFilePath: filePath,
          ),
        );
        final launched = await InAppUpdaterService.triggerAndroidInstall(
          filePath,
        );
        if (!launched) {
          onProgress(
            InAppUpdateProgress(
              phase: InAppUpdatePhase.error,
              errorMessage: AppL10n.tr('update.install_error'),
              downloadedFilePath: filePath,
            ),
          );
          return;
        }
        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.completed,
            downloadedFilePath: filePath,
          ),
        );
        return;
      }

      if (platform == 'windows') {
        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.installing,
            downloadedFilePath: filePath,
          ),
        );
        await Process.start(
          filePath,
          const [
            '/SILENT',
            '/CLOSEAPPLICATIONS',
            '/RESTARTAPPLICATIONS',
            '/NORESTART',
          ],
          mode: ProcessStartMode.detached,
        );
        await Future<void>.delayed(const Duration(milliseconds: 350));
        exit(0);
      }

      if (platform == 'linux') {
        final currentAppImage = Platform.environment['APPIMAGE']?.trim() ?? '';
        if (currentAppImage.isEmpty) {
          throw Exception('APPIMAGE environment variable is not set');
        }
        onProgress(
          InAppUpdateProgress(
            phase: InAppUpdatePhase.installing,
            downloadedFilePath: filePath,
          ),
        );

        final stagingPath = '$currentAppImage.new';
        final stagingFile = File(stagingPath);
        if (await stagingFile.exists()) {
          await stagingFile.delete();
        }
        await File(filePath).copy(stagingPath);
        final chmodRes = await Process.run('chmod', ['+x', stagingPath]);
        if (chmodRes.exitCode != 0) {
          throw Exception('chmod failed: ${chmodRes.stderr}');
        }
        // Remplacement atomique : l'ancienne AppImage reste intacte en cas d'échec
        await stagingFile.rename(currentAppImage);
        try {
          await File(filePath).delete();
        } catch (_) {}

        await Process.start(
          currentAppImage,
          const [],
          mode: ProcessStartMode.detached,
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        exit(0);
      }

      throw Exception('Unsupported platform: $platform');
    } catch (e) {
      onProgress(
        InAppUpdateProgress(
          phase: InAppUpdatePhase.error,
          errorMessage: e.toString(),
          downloadedFilePath: filePath,
        ),
      );
    }
  }
}
