import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/edu_game.dart';
import 'auth_service.dart';

/// Service de gestion des mini-jeux éducatifs téléchargeables Ngenou.
///
/// Principes clés :
/// - Aucun pack de jeu jouable n'est pré-embarqué dans l'APK/binaire : chaque
///   module doit être téléchargé depuis le site (`www.ngenou.top/games/`) avec
///   bascule automatique vers le dépôt `Francko0237/Assets-Ngenou`.
/// - Déblocage cumulatif par niveau : un utilisateur voit et peut télécharger
///   tous les jeux dont `minLevelRank <= userRank` (jamais au-dessus).
/// - Points **sans plafond journalier** : chaque partie cumule de vrais points
///   en local et côté Supabase (prêt pour le futur classement mondial).
class EduGamesService extends ChangeNotifier {
  EduGamesService._();
  static final EduGamesService instance = EduGamesService._();

  static const String primaryBaseUrl = 'https://www.ngenou.top/games';
  static const String fallbackBaseUrl =
      'https://raw.githubusercontent.com/Francko0237/Assets-Ngenou/main/games';

  static const String _manifestCacheKey = 'ngenou_games_manifest_cache_v1';
  static const String _installedIdsKey = 'ngenou_games_installed_ids_v1';
  static const String _statsCacheKey = 'ngenou_games_stats_v1';
  static const String _pendingSyncKey = 'ngenou_games_pending_sync_v1';
  static const String _totalPointsKey = 'ngenou_games_total_points_v1';

  List<EduGameDefinition> _catalog = [];
  Set<String> _installedIds = {};
  final Set<String> _downloadingIds = {};
  final Map<String, double> _downloadProgress = {};
  Map<String, EduGameStats> _statsByGame = {};
  int _totalPoints = 0;
  int _userRank = GameLevelRank.primaire;
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;

  List<EduGameDefinition> get allCatalog => List.unmodifiable(_catalog);

  /// Jeux visibles et accessibles pour le niveau courant (cumulatif vers le bas).
  List<EduGameDefinition> get unlockedGames => _catalog
      .where(
        (g) => GameLevelRank.isUnlocked(
          userRank: _userRank,
          minLevelRank: g.minLevelRank,
        ),
      )
      .toList();

  /// Paliers de niveau débloqués (du Primaire jusqu'au rang de l'utilisateur).
  List<int> get unlockedLevelRanks =>
      GameLevelRank.all.where((r) => r <= _userRank).toList();

  int get userRank => _userRank;
  int get totalPoints => _totalPoints;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;
  Set<String> get installedIds => Set.unmodifiable(_installedIds);

  bool isInstalled(String gameId) => _installedIds.contains(gameId);
  bool isDownloading(String gameId) => _downloadingIds.contains(gameId);
  double downloadProgress(String gameId) => _downloadProgress[gameId] ?? 0.0;

  EduGameStats statsFor(String gameId) =>
      _statsByGame[gameId] ?? const EduGameStats();

  EduGameDefinition? findById(String gameId) {
    for (final g in _catalog) {
      if (g.id == gameId) return g;
    }
    return null;
  }

  Future<void> init({bool forceRefresh = false}) async {
    if (_isInitialized && !forceRefresh) {
      await refreshUserRank();
      if (_catalog.isEmpty && !_isLoading) {
        await refreshCatalog(silent: false);
      }
      return;
    }
    await _loadLocalState();
    await refreshUserRank();
    await refreshCatalog(silent: _catalog.isNotEmpty);
    _isInitialized = true;
    await flushPendingSync();
  }

  Future<void> refreshUserRank() async {
    try {
      final results = await Future.wait([
        AuthService.getSchoolGrade(),
        AuthService.getSchoolLevel(),
        AuthService.getUserRole(),
      ]);
      final nextRank = GameLevelRank.resolveUserRank(
        schoolGrade: results[0],
        schoolLevel: results[1],
        role: results[2],
      );
      if (nextRank != _userRank) {
        _userRank = nextRank;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[EduGamesService] refreshUserRank error: $e');
    }
  }

  Future<void> _loadLocalState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _installedIds = (prefs.getStringList(_installedIdsKey) ?? const []).toSet();
      _totalPoints = prefs.getInt(_totalPointsKey) ?? 0;

      final statsRaw = prefs.getString(_statsCacheKey);
      if (statsRaw != null && statsRaw.isNotEmpty) {
        final decoded = json.decode(statsRaw);
        if (decoded is Map) {
          _statsByGame = decoded.map(
            (k, v) => MapEntry(
              k.toString(),
              EduGameStats.fromJson(Map<String, dynamic>.from(v as Map)),
            ),
          );
        }
      }

      final manifestRaw = prefs.getString(_manifestCacheKey);
      if (manifestRaw != null && manifestRaw.isNotEmpty) {
        _applyManifestJson(manifestRaw);
      }

      await _verifyInstalledOnDisk();
    } catch (e) {
      debugPrint('[EduGamesService] _loadLocalState error: $e');
    }
  }

  Future<Directory> _gamesRootDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'ngenou_games'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _verifyInstalledOnDisk() async {
    if (kIsWeb) return;
    try {
      final root = await _gamesRootDir();
      final verified = <String>{};
      for (final id in _installedIds) {
        final f = File(p.join(root.path, id, 'bundle.json'));
        if (await f.exists() && await f.length() > 2) {
          verified.add(id);
        }
      }
      _installedIds = verified;
    } catch (e) {
      debugPrint('[EduGamesService] _verifyInstalledOnDisk error: $e');
    }
  }

  void _applyManifestJson(String raw) {
    final decoded = json.decode(raw);
    if (decoded is! Map) return;
    final list = decoded['games'];
    if (list is! List) return;
    _catalog = list
        .whereType<Map>()
        .map((m) => EduGameDefinition.fromJson(Map<String, dynamic>.from(m)))
        .where((g) => g.id.isNotEmpty && g.engine != EduGameEngine.unknown)
        .map((g) => g.copyWith(isInstalled: _installedIds.contains(g.id)))
        .toList();
  }

  /// Charge le catalogue depuis `www.ngenou.top/games/manifest.json`
  /// puis bascule automatiquement vers `Assets-Ngenou` si indisponible.
  Future<void> refreshCatalog({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    String? body;
    final urls = [
      '$primaryBaseUrl/manifest.json',
      '$fallbackBaseUrl/manifest.json',
    ];
    for (final url in urls) {
      try {
        final res = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final parsed = json.decode(res.body);
          if (parsed is Map && parsed['games'] is List) {
            body = res.body;
            break;
          }
        }
      } catch (e) {
        debugPrint('[EduGamesService] Manifest fetch failed ($url): $e');
      }
    }

    if (body != null) {
      _applyManifestJson(body);
      _error = null;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_manifestCacheKey, body);
      } catch (_) {}
    } else if (_catalog.isEmpty) {
      _error = 'network';
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Télécharge le bundle jouable d'un jeu directement depuis le site
  /// (bascule automatique vers `Assets-Ngenou`).
  Future<bool> downloadGame(EduGameDefinition game) async {
    if (kIsWeb) return false;
    if (_downloadingIds.contains(game.id)) return false;

    _downloadingIds.add(game.id);
    _downloadProgress[game.id] = 0.05;
    _error = null;
    notifyListeners();

    final cleanPath = game.bundlePath.replaceFirst(RegExp(r'^/+'), '');
    final candidateUrls = [
      '$primaryBaseUrl/$cleanPath',
      '$fallbackBaseUrl/$cleanPath',
    ];

    Uint8List? downloadedBytes;
    for (final url in candidateUrls) {
      try {
        final client = http.Client();
        try {
          final req = http.Request('GET', Uri.parse(url));
          final streamed =
              await client.send(req).timeout(const Duration(seconds: 20));
          if (streamed.statusCode != 200) continue;

          final total = streamed.contentLength ?? game.sizeBytes;
          final chunks = <int>[];
          await for (final chunk in streamed.stream) {
            chunks.addAll(chunk);
            if (total > 0) {
              _downloadProgress[game.id] =
                  (chunks.length / total).clamp(0.05, 0.96);
              notifyListeners();
            }
          }
          final bytes = Uint8List.fromList(chunks);
          // Validation minimale JSON avant installation
          final text = utf8.decode(bytes);
          final decoded = json.decode(text);
          if (decoded is Map) {
            downloadedBytes = bytes;
            break;
          }
        } finally {
          client.close();
        }
      } catch (e) {
        debugPrint('[EduGamesService] Download failed ($url): $e');
      }
    }

    if (downloadedBytes == null) {
      _downloadingIds.remove(game.id);
      _downloadProgress.remove(game.id);
      _error = 'download_failed';
      notifyListeners();
      return false;
    }

    try {
      final root = await _gamesRootDir();
      final gameDir = Directory(p.join(root.path, game.id));
      if (!await gameDir.exists()) {
        await gameDir.create(recursive: true);
      }
      final tmpFile = File(p.join(gameDir.path, 'bundle.json.tmp'));
      final finalFile = File(p.join(gameDir.path, 'bundle.json'));
      await tmpFile.writeAsBytes(downloadedBytes, flush: true);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(finalFile.path);

      final metaFile = File(p.join(gameDir.path, 'meta.json'));
      await metaFile.writeAsString(json.encode(game.toJson()), flush: true);

      _installedIds.add(game.id);
      _catalog = _catalog
          .map((g) => g.id == game.id ? g.copyWith(isInstalled: true) : g)
          .toList();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_installedIdsKey, _installedIds.toList());

      _downloadProgress[game.id] = 1.0;
      _downloadingIds.remove(game.id);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[EduGamesService] Save bundle error: $e');
      _downloadingIds.remove(game.id);
      _downloadProgress.remove(game.id);
      _error = 'save_failed';
      notifyListeners();
      return false;
    }
  }

  /// Supprime un pack téléchargé pour libérer de l'espace local.
  Future<void> uninstallGame(String gameId) async {
    if (kIsWeb) return;
    try {
      final root = await _gamesRootDir();
      final gameDir = Directory(p.join(root.path, gameId));
      if (await gameDir.exists()) {
        await gameDir.delete(recursive: true);
      }
      _installedIds.remove(gameId);
      _catalog = _catalog
          .map((g) => g.id == gameId ? g.copyWith(isInstalled: false) : g)
          .toList();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_installedIdsKey, _installedIds.toList());
      notifyListeners();
    } catch (e) {
      debugPrint('[EduGamesService] uninstallGame error: $e');
    }
  }

  /// Lit le `bundle.json` téléchargé localement pour lancer le moteur.
  Future<Map<String, dynamic>?> loadLocalBundle(String gameId) async {
    if (kIsWeb) return null;
    try {
      final root = await _gamesRootDir();
      final file = File(p.join(root.path, gameId, 'bundle.json'));
      if (!await file.exists()) {
        _installedIds.remove(gameId);
        notifyListeners();
        return null;
      }
      final raw = await file.readAsString();
      final decoded = json.decode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e) {
      debugPrint('[EduGamesService] loadLocalBundle error ($gameId): $e');
    }
    return null;
  }

  /// Enregistre une partie terminée **SANS plafond journalier** :
  /// chaque point gagné s'ajoute au total local et est envoyé à Supabase
  /// pour préparer le classement mondial.
  Future<void> recordSession(EduGameSessionResult session) async {
    final prev = _statsByGame[session.gameId] ?? const EduGameStats();
    final safePoints = session.pointsEarned < 0 ? 0 : session.pointsEarned;
    _statsByGame[session.gameId] = EduGameStats(
      bestScore: session.score > prev.bestScore ? session.score : prev.bestScore,
      totalPoints: prev.totalPoints + safePoints,
      playsCount: prev.playsCount + 1,
      lastPlayedAt: session.playedAt,
    );
    _totalPoints += safePoints;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_totalPointsKey, _totalPoints);
      await prefs.setString(
        _statsCacheKey,
        json.encode(_statsByGame.map((k, v) => MapEntry(k, v.toJson()))),
      );
    } catch (_) {}

    final synced = await _pushSessionToSupabase(session);
    if (!synced) {
      await _enqueuePendingSync(session);
    }
  }

  Future<bool> _pushSessionToSupabase(EduGameSessionResult session) async {
    if (!AuthService.isAuthenticated) return false;
    try {
      await Supabase.instance.client.rpc(
        'record_game_score',
        params: {
          'p_game_id': session.gameId,
          'p_engine': session.engine.wireKey,
          'p_level_rank': session.levelRank,
          'p_score': session.score,
          'p_points_earned': session.pointsEarned,
          'p_duration_seconds': session.durationSeconds,
          'p_won': session.won,
        },
      );
      return true;
    } catch (e) {
      debugPrint('[EduGamesService] Supabase sync deferred: $e');
      return false;
    }
  }

  Future<void> _enqueuePendingSync(EduGameSessionResult session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingSyncKey);
      final list = raw != null && raw.isNotEmpty
          ? (json.decode(raw) as List).cast<Map<String, dynamic>>()
          : <Map<String, dynamic>>[];
      list.add(session.toJson());
      // Conserve au plus 200 sessions hors-ligne en attente
      final trimmed =
          list.length > 200 ? list.sublist(list.length - 200) : list;
      await prefs.setString(_pendingSyncKey, json.encode(trimmed));
    } catch (_) {}
  }

  /// Synchronise les parties jouées hors-ligne dès que le réseau revient.
  Future<void> flushPendingSync() async {
    if (!AuthService.isAuthenticated) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingSyncKey);
      if (raw == null || raw.isEmpty) return;
      final list = (json.decode(raw) as List)
          .whereType<Map>()
          .map((m) => EduGameSessionResult.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (list.isEmpty) return;

      final remaining = <Map<String, dynamic>>[];
      for (final s in list) {
        final ok = await _pushSessionToSupabase(s);
        if (!ok) {
          remaining.add(s.toJson());
        }
      }
      if (remaining.isEmpty) {
        await prefs.remove(_pendingSyncKey);
      } else {
        await prefs.setString(_pendingSyncKey, json.encode(remaining));
      }
    } catch (_) {}
  }
}
