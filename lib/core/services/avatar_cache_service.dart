import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Cache local mémoire + disque des photos de profil et icônes de groupe.
///
/// Architecture à 2 niveaux :
/// 1. **Miniatures très basse qualité** (`_thumb.png`, 48×48 px, quelques Ko) :
///    affichées dans les avatars et disponibles 100 % hors-ligne pour les amis,
///    contacts DM, profils consultés et un sous-ensemble prioritaire de membres
///    de groupe.
/// 2. **HD à la demande** (`_hd.img`) : téléchargée uniquement lorsque
///    l'utilisateur clique pour voir une photo de profil en grand.
class AvatarCacheService extends ChangeNotifier {
  AvatarCacheService._();
  static final AvatarCacheService instance = AvatarCacheService._();

  static const int _maxMemEntries = 140;
  static const int _maxHdMemEntries = 24;
  static const int _lowResThumbSize = 48;

  final LinkedHashMap<String, Uint8List> _mem =
      LinkedHashMap<String, Uint8List>();
  final LinkedHashMap<String, Uint8List> _memHd =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Map<String, Future<Uint8List?>> _inFlightHd = {};
  final Set<String> _failedUrls = {};
  Directory? _cacheDir;
  bool _retryingFailed = false;

  String _stableKey(String url) {
    // Double FNV-1a 32-bit pour un nom de fichier déterministe
    int h1 = 0x811c9dc5;
    int h2 = 0x01000193;
    for (final code in url.codeUnits) {
      h1 ^= code;
      h1 = (h1 * 0x01000193) & 0xffffffff;
      h2 ^= (code + 17);
      h2 = (h2 * 0x85ebca6b) & 0xffffffff;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}_${url.length}';
  }

  Future<Directory?> _ensureDir() async {
    if (kIsWeb) return null;
    if (_cacheDir != null) return _cacheDir;
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory('${support.path}${Platform.pathSeparator}avatar_cache');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  void _putMem(String url, Uint8List bytes) {
    _mem.remove(url);
    _mem[url] = bytes;
    while (_mem.length > _maxMemEntries) {
      _mem.remove(_mem.keys.first);
    }
  }

  void _putHdMem(String url, Uint8List bytes) {
    _memHd.remove(url);
    _memHd[url] = bytes;
    while (_memHd.length > _maxHdMemEntries) {
      _memHd.remove(_memHd.keys.first);
    }
  }

  /// Réduit une image en miniature très basse qualité (48×48 px PNG) pour un
  /// stockage hors-ligne ultra-léger.
  Future<Uint8List> _downscaleToLowResThumb(Uint8List rawBytes) async {
    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: _lowResThumbSize,
        targetHeight: _lowResThumbSize,
      );
      frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (data != null && data.lengthInBytes > 0) {
        return data.buffer.asUint8List();
      }
    } catch (_) {
      // Fallback silencieux si le codec ne supporte pas ce format.
    } finally {
      try {
        frame?.image.dispose();
      } catch (_) {}
      try {
        codec?.dispose();
      } catch (_) {}
    }
    return rawBytes;
  }

  /// Accès synchrone à la miniature en mémoire pour un rendu instantané.
  Uint8List? getCachedSync(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final clean = url.trim();
    final bytes = _mem.remove(clean);
    if (bytes != null) {
      _mem[clean] = bytes;
    }
    return bytes;
  }

  /// Accès synchrone à la version HD si déjà chargée en mémoire.
  Uint8List? getCachedHdSync(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final clean = url.trim();
    final bytes = _memHd.remove(clean);
    if (bytes != null) {
      _memHd[clean] = bytes;
    }
    return bytes;
  }

  /// Lit la miniature depuis mémoire ou disque sans jamais appeler le réseau.
  Future<Uint8List?> getExistingThumbBytes(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return null;
    final memHit = getCachedSync(clean);
    if (memHit != null) return memHit;
    final diskHit = await _readThumbFromDisk(clean);
    if (diskHit != null && diskHit.isNotEmpty) {
      _putMem(clean, diskHit);
      return diskHit;
    }
    return null;
  }

  /// Lit la version HD depuis mémoire ou disque sans jamais appeler le réseau.
  Future<Uint8List?> getExistingHdBytes(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return null;
    final memHit = getCachedHdSync(clean);
    if (memHit != null) return memHit;
    final diskHit = await _readHdFromDisk(clean);
    if (diskHit != null && diskHit.isNotEmpty) {
      _putHdMem(clean, diskHit);
      return diskHit;
    }
    return null;
  }

  /// Précharge une miniature très basse qualité en arrière-plan.
  void prefetch(String? url, {bool persistToDisk = true}) {
    if (url == null || url.trim().isEmpty) return;
    final clean = url.trim();
    if (_mem.containsKey(clean) || _inFlight.containsKey(clean)) return;
    getOrFetch(clean, persistToDisk: persistToDisk);
  }

  /// Charge la miniature : mémoire -> disque -> réseau (puis downscale 48×48 px).
  /// Si [persistToDisk] vaut `false`, la miniature reste uniquement en mémoire
  /// de session (permet d'éviter de stocker les avatars de tout un grand groupe).
  Future<Uint8List?> getOrFetch(
    String url, {
    bool forceRetry = false,
    bool persistToDisk = true,
  }) {
    final clean = url.trim();
    if (clean.isEmpty) return Future.value(null);

    if (!forceRetry) {
      final memHit = getCachedSync(clean);
      if (memHit != null) return Future.value(memHit);
      if (_failedUrls.contains(clean)) return Future.value(null);
    }

    final ongoing = _inFlight[clean];
    if (ongoing != null) return ongoing;

    final future = _fetchThumbInternal(
      clean,
      forceRetry: forceRetry,
      persistToDisk: persistToDisk,
    );
    _inFlight[clean] = future;
    future.whenComplete(() {
      if (identical(_inFlight[clean], future)) {
        _inFlight.remove(clean);
      }
    });
    return future;
  }

  Future<Uint8List?> _fetchThumbInternal(
    String url, {
    required bool forceRetry,
    required bool persistToDisk,
  }) async {
    // 1. Disque (miniature basse qualité)
    if (!forceRetry) {
      final diskBytes = await _readThumbFromDisk(url);
      if (diskBytes != null && diskBytes.isNotEmpty) {
        _putMem(url, diskBytes);
        _failedUrls.remove(url);
        notifyListeners();
        return diskBytes;
      }
    }

    // 2. Réseau (hors web)
    if (kIsWeb) return null;
    final raw = await _downloadRawBytes(url);
    if (raw != null && raw.isNotEmpty) {
      final thumb = await _downscaleToLowResThumb(raw);
      _putMem(url, thumb);
      _failedUrls.remove(url);
      if (persistToDisk) {
        await _writeThumbToDisk(url, thumb);
      }
      notifyListeners();
      return thumb;
    }

    _failedUrls.add(url);
    return null;
  }

  /// Télécharge la photo de profil en qualité originale (HD) à la demande
  /// et la persiste localement. Vérifie d'abord le cache local (100 % hors-ligne).
  Future<Uint8List?> downloadHdAvatar(String url) {
    final clean = url.trim();
    if (clean.isEmpty) return Future.value(null);

    final memHit = getCachedHdSync(clean);
    if (memHit != null) return Future.value(memHit);

    final ongoing = _inFlightHd[clean];
    if (ongoing != null) return ongoing;

    final future = _downloadHdInternal(clean);
    _inFlightHd[clean] = future;
    future.whenComplete(() {
      if (identical(_inFlightHd[clean], future)) {
        _inFlightHd.remove(clean);
      }
    });
    return future;
  }

  Future<Uint8List?> _downloadHdInternal(String url) async {
    // 1. Disque HD déjà présent
    final diskHd = await _readHdFromDisk(url);
    if (diskHd != null && diskHd.isNotEmpty) {
      _putHdMem(url, diskHd);
      notifyListeners();
      return diskHd;
    }

    if (kIsWeb) return null;
    final raw = await _downloadRawBytes(url, timeoutSeconds: 12);
    if (raw == null || raw.isEmpty) return null;

    _putHdMem(url, raw);
    await _writeHdToDisk(url, raw);

    // Garantir aussi une miniature basse qualité locale si absente
    if (!_mem.containsKey(url)) {
      final thumb = await _downscaleToLowResThumb(raw);
      _putMem(url, thumb);
      await _writeThumbToDisk(url, thumb);
    }

    _failedUrls.remove(url);
    notifyListeners();
    return raw;
  }

  Future<Uint8List?> _downloadRawBytes(
    String url, {
    int timeoutSeconds = 6,
  }) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
        return null;
      }
      final client = HttpClient()
        ..connectionTimeout = Duration(seconds: timeoutSeconds);
      try {
        final request = await client
            .getUrl(uri)
            .timeout(Duration(seconds: timeoutSeconds));
        final response = await request.close().timeout(
          Duration(seconds: timeoutSeconds),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final builder = BytesBuilder(copy: false);
          await for (final chunk in response) {
            builder.add(chunk);
          }
          return builder.takeBytes();
        }
      } finally {
        client.close(force: false);
      }
    } catch (_) {
      // Hors-ligne ou serveur inaccessible.
    }
    return null;
  }

  Future<Uint8List?> _readThumbFromDisk(String url) async {
    final dir = await _ensureDir();
    if (dir == null) return null;
    final key = _stableKey(url);
    try {
      final thumbFile = File('${dir.path}${Platform.pathSeparator}${key}_thumb.png');
      if (await thumbFile.exists()) {
        return await thumbFile.readAsBytes();
      }
      // Compatibilité douce avec l'ancien fichier `<hash>.img`
      final legacyFile = File('${dir.path}${Platform.pathSeparator}$key.img');
      if (await legacyFile.exists()) {
        final raw = await legacyFile.readAsBytes();
        if (raw.isNotEmpty) {
          final thumb = await _downscaleToLowResThumb(raw);
          await _writeThumbToDisk(url, thumb);
          return thumb;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeThumbToDisk(String url, Uint8List bytes) async {
    final dir = await _ensureDir();
    if (dir == null) return;
    try {
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_stableKey(url)}_thumb.png',
      );
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {}
  }

  Future<Uint8List?> _readHdFromDisk(String url) async {
    final dir = await _ensureDir();
    if (dir == null) return null;
    try {
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_stableKey(url)}_hd.img',
      );
      if (await file.exists()) {
        return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeHdToDisk(String url, Uint8List bytes) async {
    final dir = await _ensureDir();
    if (dir == null) return;
    try {
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_stableKey(url)}_hd.img',
      );
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {}
  }

  /// Retente automatiquement le téléchargement des avatars en échec au retour en ligne.
  Future<void> retryFailedAvatars() async {
    if (_retryingFailed || _failedUrls.isEmpty) return;
    _retryingFailed = true;
    try {
      final targets = _failedUrls.toList();
      const batchSize = 4;
      for (int i = 0; i < targets.length; i += batchSize) {
        final end =
            (i + batchSize < targets.length) ? i + batchSize : targets.length;
        final batch = targets.sublist(i, end);
        await Future.wait(batch.map((u) => getOrFetch(u, forceRetry: true)));
      }
    } finally {
      _retryingFailed = false;
    }
  }
}
