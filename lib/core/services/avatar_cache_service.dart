import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Cache local mémoire + disque des photos de profil et icônes de groupe.
///
/// - Retourne instantanément les octets en mémoire si disponibles (`getCachedSync`).
/// - Persiste chaque photo téléchargée dans `<ApplicationSupportDirectory>/avatar_cache/`.
/// - Garde trace des URL en échec pour les retélécharger automatiquement dès le retour
///   de la connexion via [retryFailedAvatars].
class AvatarCacheService extends ChangeNotifier {
  AvatarCacheService._();
  static final AvatarCacheService instance = AvatarCacheService._();

  static const int _maxMemEntries = 120;

  final LinkedHashMap<String, Uint8List> _mem =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Set<String> _failedUrls = {};
  Directory? _cacheDir;
  bool _retryingFailed = false;

  String _stableKey(String url) {
    // Double FNV-1a 32-bit pour un nom de fichier déterministe et sans collision évidente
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

  /// Accès synchrone au cache mémoire pour un rendu instantané sans clignotement.
  Uint8List? getCachedSync(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final clean = url.trim();
    final bytes = _mem.remove(clean);
    if (bytes != null) {
      _mem[clean] = bytes;
    }
    return bytes;
  }

  /// Précharge une image de profil en arrière-plan (sans bloquer l'UI).
  void prefetch(String? url) {
    if (url == null || url.trim().isEmpty) return;
    final clean = url.trim();
    if (_mem.containsKey(clean) || _inFlight.containsKey(clean)) return;
    getOrFetch(clean);
  }

  /// Charge depuis mémoire -> disque -> réseau. Met en cache disque et notifie les widgets
  /// dès que l'image devient disponible (ou après un retour en ligne).
  Future<Uint8List?> getOrFetch(String url, {bool forceRetry = false}) {
    final clean = url.trim();
    if (clean.isEmpty) return Future.value(null);

    if (!forceRetry) {
      final memHit = getCachedSync(clean);
      if (memHit != null) return Future.value(memHit);
      if (_failedUrls.contains(clean)) return Future.value(null);
    }

    final ongoing = _inFlight[clean];
    if (ongoing != null) return ongoing;

    final future = _fetchInternal(clean, forceRetry: forceRetry);
    _inFlight[clean] = future;
    future.whenComplete(() {
      if (identical(_inFlight[clean], future)) {
        _inFlight.remove(clean);
      }
    });
    return future;
  }

  Future<Uint8List?> _fetchInternal(
    String url, {
    required bool forceRetry,
  }) async {
    // 1. Disque
    if (!forceRetry) {
      final diskBytes = await _readFromDisk(url);
      if (diskBytes != null && diskBytes.isNotEmpty) {
        _putMem(url, diskBytes);
        _failedUrls.remove(url);
        notifyListeners();
        return diskBytes;
      }
    }

    // 2. Réseau (hors web uniquement via HttpClient, sinon ignoré proprement)
    if (kIsWeb) return null;
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
        return null;
      }
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      try {
        final request = await client.getUrl(uri).timeout(const Duration(seconds: 6));
        final response = await request.close().timeout(const Duration(seconds: 6));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final builder = BytesBuilder(copy: false);
          await for (final chunk in response) {
            builder.add(chunk);
          }
          final bytes = builder.takeBytes();
          if (bytes.isNotEmpty) {
            _putMem(url, bytes);
            _failedUrls.remove(url);
            await _writeToDisk(url, bytes);
            notifyListeners();
            return bytes;
          }
        }
      } finally {
        client.close(force: false);
      }
    } catch (_) {
      // Hors-ligne ou serveur inaccessible : on retentera au retour de la connexion.
    }

    _failedUrls.add(url);
    return null;
  }

  Future<Uint8List?> _readFromDisk(String url) async {
    final dir = await _ensureDir();
    if (dir == null) return null;
    try {
      final file = File('${dir.path}${Platform.pathSeparator}${_stableKey(url)}.img');
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeToDisk(String url, Uint8List bytes) async {
    final dir = await _ensureDir();
    if (dir == null) return;
    try {
      final file = File('${dir.path}${Platform.pathSeparator}${_stableKey(url)}.img');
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
        final end = (i + batchSize < targets.length) ? i + batchSize : targets.length;
        final batch = targets.sublist(i, end);
        await Future.wait(batch.map((u) => getOrFetch(u, forceRetry: true)));
      }
    } finally {
      _retryingFailed = false;
    }
  }
}
