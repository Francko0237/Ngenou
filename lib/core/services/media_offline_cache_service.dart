import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Cache local disque persistant pour les médias de chat, groupes, projets
/// et publications (images, vocaux/audios, PDF et documents).
///
/// - Tout fichier téléchargé (ou envoyé) est stocké sous
///   `<ApplicationSupportDirectory>/media_cache/<hash>.<ext>`.
/// - Une fois présent sur disque, il est toujours servi localement même en
///   ligne (zéro requête Supabase redondante tant qu'il n'est pas supprimé ou
///   modifié) et reste 100 % accessible hors-ligne.
class MediaOfflineCacheService extends ChangeNotifier {
  MediaOfflineCacheService._();
  static final MediaOfflineCacheService instance = MediaOfflineCacheService._();

  static const Set<String> _allowedExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'm4a',
    'mp3',
    'wav',
    'ogg',
    'aac',
    'pdf',
    'doc',
    'docx',
    'ppt',
    'pptx',
    'xls',
    'xlsx',
    'txt',
    'zip',
  };

  final Map<String, String> _knownPaths = {};
  final Map<String, Future<String?>> _inFlight = {};
  Directory? _cacheDir;

  String _stableHash(String key) {
    int h1 = 0x811c9dc5;
    int h2 = 0x01000193;
    for (final code in key.codeUnits) {
      h1 ^= code;
      h1 = (h1 * 0x01000193) & 0xffffffff;
      h2 ^= (code + 17);
      h2 = (h2 * 0x85ebca6b) & 0xffffffff;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}_${key.length}';
  }

  String _extractExtension({String? fileName, String? url}) {
    String? candidate;
    if (fileName != null && fileName.trim().isNotEmpty) {
      final dot = fileName.lastIndexOf('.');
      if (dot != -1 && dot < fileName.length - 1) {
        candidate = fileName.substring(dot + 1).toLowerCase().trim();
      }
    }
    if ((candidate == null || !_allowedExtensions.contains(candidate)) &&
        url != null &&
        url.trim().isNotEmpty) {
      final uri = Uri.tryParse(url.trim());
      final seg = uri != null ? uri.path : url.split('?').first;
      final dot = seg.lastIndexOf('.');
      if (dot != -1 && dot < seg.length - 1) {
        candidate = seg.substring(dot + 1).toLowerCase().trim();
      }
    }
    if (candidate != null && _allowedExtensions.contains(candidate)) {
      return candidate;
    }
    return 'bin';
  }

  Future<Directory?> _ensureDir() async {
    if (kIsWeb) return null;
    if (_cacheDir != null) return _cacheDir;
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(
        '${support.path}${Platform.pathSeparator}media_cache',
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _targetPathFor(
    String key, {
    String? fileName,
    String? url,
  }) async {
    final dir = await _ensureDir();
    if (dir == null) return null;
    final ext = _extractExtension(fileName: fileName, url: url ?? key);
    return '${dir.path}${Platform.pathSeparator}${_stableHash(key)}.$ext';
  }

  /// Retourne instantanément le chemin local s'il est déjà connu en mémoire.
  String? getLocalPathSync(String? key) {
    if (kIsWeb || key == null || key.trim().isEmpty) return null;
    return _knownPaths[key.trim()];
  }

  /// Vérifie mémoire puis disque sans jamais déclencher d'appel réseau.
  Future<String?> getExistingLocalPath(
    String key, {
    String? fileName,
  }) async {
    if (kIsWeb) return null;
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return null;

    final mem = _knownPaths[cleanKey];
    if (mem != null) {
      try {
        final f = File(mem);
        if (await f.exists() && await f.length() > 0) {
          return mem;
        }
      } catch (_) {}
      _knownPaths.remove(cleanKey);
    }

    final target = await _targetPathFor(
      cleanKey,
      fileName: fileName,
      url: cleanKey,
    );
    if (target != null) {
      try {
        final f = File(target);
        if (await f.exists() && await f.length() > 0) {
          _knownPaths[cleanKey] = target;
          return target;
        }
      } catch (_) {}
    }

    // Repli : chercher si un fichier avec le même hash existe déjà sous une
    // autre extension (ex. quand fileName n'était pas passé lors du cache).
    final dir = await _ensureDir();
    if (dir != null) {
      try {
        final prefix = '${_stableHash(cleanKey)}.';
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File) {
            final name = entity.uri.pathSegments.isNotEmpty
                ? entity.uri.pathSegments.last
                : entity.path.split(Platform.pathSeparator).last;
            if (name.startsWith(prefix) && !name.endsWith('.tmp')) {
              if (await entity.length() > 0) {
                _knownPaths[cleanKey] = entity.path;
                return entity.path;
              }
            }
          }
        }
      } catch (_) {}
    }

    return null;
  }

  /// Charge d'abord depuis le disque local (même en ligne). Télécharge et
  /// persiste localement seulement si absent.
  Future<String?> getOrDownload(
    String url, {
    String? cacheKey,
    String? fileName,
    bool allowNetwork = true,
  }) {
    if (kIsWeb) return Future.value(null);
    final effectiveKey = (cacheKey != null && cacheKey.trim().isNotEmpty)
        ? cacheKey.trim()
        : url.trim();
    if (effectiveKey.isEmpty) return Future.value(null);

    final ongoing = _inFlight[effectiveKey];
    if (ongoing != null) return ongoing;

    final future = _getOrDownloadInternal(
      url: url.trim(),
      effectiveKey: effectiveKey,
      fileName: fileName,
      allowNetwork: allowNetwork,
    );
    _inFlight[effectiveKey] = future;
    future.whenComplete(() {
      if (identical(_inFlight[effectiveKey], future)) {
        _inFlight.remove(effectiveKey);
      }
    });
    return future;
  }

  Future<String?> _getOrDownloadInternal({
    required String url,
    required String effectiveKey,
    String? fileName,
    required bool allowNetwork,
  }) async {
    final existing = await getExistingLocalPath(
      effectiveKey,
      fileName: fileName,
    );
    if (existing != null) return existing;

    if (!allowNetwork || url.isEmpty) return null;

    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return null;
    }

    final targetPath = await _targetPathFor(
      effectiveKey,
      fileName: fileName,
      url: url,
    );
    if (targetPath == null) return null;

    final tmpFile = File('$targetPath.tmp');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request =
          await client.getUrl(uri).timeout(const Duration(seconds: 15));
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return null;

      await tmpFile.writeAsBytes(bytes, flush: true);
      final finalFile = File(targetPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(targetPath);

      _knownPaths[effectiveKey] = targetPath;
      notifyListeners();
      return targetPath;
    } catch (_) {
      try {
        if (await tmpFile.exists()) await tmpFile.delete();
      } catch (_) {}
      return null;
    } finally {
      client.close(force: false);
    }
  }

  /// Sauvegarde directement des octets déjà en mémoire (ex. après upload d'un
  /// média envoyé par l'utilisateur) pour un affichage immédiat et hors-ligne.
  Future<String?> saveBytes(
    String key,
    Uint8List bytes, {
    String? fileName,
  }) async {
    if (kIsWeb || bytes.isEmpty) return null;
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return null;
    final targetPath = await _targetPathFor(
      cleanKey,
      fileName: fileName,
      url: cleanKey,
    );
    if (targetPath == null) return null;

    final tmpFile = File('$targetPath.tmp');
    try {
      await tmpFile.writeAsBytes(bytes, flush: true);
      final finalFile = File(targetPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(targetPath);
      _knownPaths[cleanKey] = targetPath;
      notifyListeners();
      return targetPath;
    } catch (_) {
      try {
        if (await tmpFile.exists()) await tmpFile.delete();
      } catch (_) {}
      return null;
    }
  }

  /// Supprime un fichier du cache local (si supprimé ou modifié côté serveur).
  Future<void> evict(String key, {String? fileName}) async {
    if (kIsWeb) return;
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return;
    final existing = await getExistingLocalPath(cleanKey, fileName: fileName);
    _knownPaths.remove(cleanKey);
    if (existing != null) {
      try {
        final f = File(existing);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Précharge un média en arrière-plan sans bloquer l'interface.
  void prefetch(String? url, {String? cacheKey, String? fileName}) {
    if (kIsWeb || url == null || url.trim().isEmpty) return;
    final effectiveKey = (cacheKey != null && cacheKey.trim().isNotEmpty)
        ? cacheKey.trim()
        : url.trim();
    if (_knownPaths.containsKey(effectiveKey) ||
        _inFlight.containsKey(effectiveKey)) {
      return;
    }
    getOrDownload(url, cacheKey: effectiveKey, fileName: fileName);
  }
}
