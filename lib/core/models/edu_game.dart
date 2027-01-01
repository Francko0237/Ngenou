import 'package:material_ui/material_ui.dart';

/// Moteurs de jeu éducatifs intégrés (aucun pack de données pré-embarqué :
/// chaque jeu est téléchargé depuis le site / Assets-Ngenou avant de jouer).
enum EduGameEngine {
  snakeMath('snake_math'),
  game2048('game_2048'),
  wordle('wordle'),
  memoryMatch('memory_match'),
  quickMath('quick_math'),
  unknown('unknown');

  final String wireKey;
  const EduGameEngine(this.wireKey);

  static EduGameEngine fromWire(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final e in EduGameEngine.values) {
      if (e.wireKey == clean) return e;
    }
    return EduGameEngine.unknown;
  }
}

/// Paliers cumulatifs de déblocage :
/// - 1 : Primaire
/// - 2 : Collège (inclut Primaire)
/// - 3 : Lycée (inclut Primaire + Collège)
/// - 4 : Supérieur / Enseignant / Admin (inclut tous les paliers)
abstract final class GameLevelRank {
  static const int primaire = 1;
  static const int college = 2;
  static const int lycee = 3;
  static const int superieur = 4;

  static const List<int> all = [primaire, college, lycee, superieur];

  /// Déduit le rang maximal de l'utilisateur à partir de sa classe précise,
  /// de son niveau général et de son rôle.
  static int resolveUserRank({
    String? schoolGrade,
    String? schoolLevel,
    String? role,
  }) {
    final cleanRole = (role ?? '').trim().toLowerCase();
    if (cleanRole == 'admin' || cleanRole == 'teacher') {
      return superieur;
    }

    final grade = (schoolGrade ?? '').trim().toLowerCase();
    if (grade.isNotEmpty) {
      if (grade == 'primaire' ||
          grade == 'sil' ||
          grade == 'cp' ||
          grade == 'ce1' ||
          grade == 'ce2' ||
          grade == 'cm1' ||
          grade == 'cm2') {
        return primaire;
      }
      if (grade == '6eme' ||
          grade == '6ème' ||
          grade == '5eme' ||
          grade == '5ème' ||
          grade == '4eme' ||
          grade == '4ème' ||
          grade == '3eme' ||
          grade == '3ème' ||
          grade == 'college') {
        return college;
      }
      if (grade == '2nde' ||
          grade == '1ere' ||
          grade == '1ère' ||
          grade == 'terminale' ||
          grade == 'lycee') {
        return lycee;
      }
      if (grade.contains('superieur') ||
          grade.contains('licence') ||
          grade.contains('master') ||
          grade.contains('univers')) {
        return superieur;
      }
    }

    final level = (schoolLevel ?? '').trim().toLowerCase();
    switch (level) {
      case 'primaire':
        return primaire;
      case 'college':
        return college;
      case 'secondaire':
      case 'lycee':
        return lycee;
      case 'superieur':
        return superieur;
      default:
        // Si le niveau n'est pas encore renseigné, on affiche uniquement
        // les jeux fondamentaux (Primaire) pour éviter de surcharger.
        return primaire;
    }
  }

  /// Vrai si un jeu/pack de rang [minLevelRank] est accessible à un utilisateur
  /// de rang [userRank] (les niveaux inférieurs restent toujours accessibles
  /// aux niveaux supérieurs, jamais l'inverse).
  static bool isUnlocked({required int userRank, required int minLevelRank}) {
    return userRank >= minLevelRank;
  }

  /// Clé l10n associée au palier.
  static String l10nKey(int rank) {
    switch (rank) {
      case primaire:
        return 'games.level_primaire';
      case college:
        return 'games.level_college';
      case lycee:
        return 'games.level_lycee';
      default:
        return 'games.level_superieur';
    }
  }

  /// Couleur d'accent distinctive par palier.
  static Color accentColor(int rank) {
    switch (rank) {
      case primaire:
        return const Color(0xFF10B981); // vert émeraude
      case college:
        return const Color(0xFF3B82F6); // bleu vif
      case lycee:
        return const Color(0xFF8B5CF6); // indigo/violet
      default:
        return const Color(0xFFF59E0B); // ambre doré
    }
  }
}

/// Définition d'un jeu/pack téléchargeable depuis le catalogue Ngenou.
class EduGameDefinition {
  final String id;
  final EduGameEngine engine;
  final String version;
  final String sizeLabel;
  final int sizeBytes;
  final int minLevelRank;
  final String subject;
  final String iconKey;
  final String colorHex;
  final String bundlePath;
  final Map<String, String> titles;
  final Map<String, String> descriptions;
  final int basePoints;
  final bool isInstalled;

  const EduGameDefinition({
    required this.id,
    required this.engine,
    required this.version,
    required this.sizeLabel,
    required this.sizeBytes,
    required this.minLevelRank,
    required this.subject,
    required this.iconKey,
    required this.colorHex,
    required this.bundlePath,
    required this.titles,
    required this.descriptions,
    this.basePoints = 10,
    this.isInstalled = false,
  });

  String titleFor(String langCode) =>
      titles[langCode] ?? titles['fr'] ?? titles['en'] ?? id;

  String descriptionFor(String langCode) =>
      descriptions[langCode] ?? descriptions['fr'] ?? descriptions['en'] ?? '';

  IconData get icon {
    switch (iconKey.toLowerCase()) {
      case 'snake':
      case 'math':
      case 'calculate':
        return Icons.calculate_rounded;
      case 'grid':
      case '2048':
        return Icons.grid_4x4_rounded;
      case 'wordle':
      case 'spellcheck':
      case 'language':
        return Icons.spellcheck_rounded;
      case 'science':
      case 'flask':
        return Icons.science_rounded;
      case 'code':
      case 'binary':
        return Icons.terminal_rounded;
      case 'memory':
      case 'pairs':
        return Icons.style_rounded;
      case 'blitz':
      case 'flash':
      case 'bolt':
        return Icons.bolt_rounded;
      default:
        return Icons.sports_esports_rounded;
    }
  }

  Color get color {
    try {
      var hex = colorHex.replaceFirst('#', '').trim();
      if (hex.length == 6) hex = 'FF$hex';
      return Color(int.parse(hex, radix: 16));
    } catch (_) {
      return GameLevelRank.accentColor(minLevelRank);
    }
  }

  factory EduGameDefinition.fromJson(
    Map<String, dynamic> json, {
    bool isInstalled = false,
  }) {
    Map<String, String> readLocalizedMap(dynamic raw, String fallback) {
      final out = <String, String>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (v != null && v.toString().trim().isNotEmpty) {
            out[k.toString().toLowerCase()] = v.toString().trim();
          }
        });
      } else if (raw is String && raw.trim().isNotEmpty) {
        out['fr'] = raw.trim();
      }
      if (out.isEmpty && fallback.trim().isNotEmpty) {
        out['fr'] = fallback.trim();
      }
      return out;
    }

    final rawId = (json['id'] ?? '').toString().trim();
    return EduGameDefinition(
      id: rawId,
      engine: EduGameEngine.fromWire(json['engine']?.toString()),
      version: (json['version'] ?? '1.0.0').toString(),
      sizeLabel: (json['size_label'] ?? json['taille'] ?? '12 Ko').toString(),
      sizeBytes: (json['size_bytes'] is num)
          ? (json['size_bytes'] as num).toInt()
          : 0,
      minLevelRank: (json['min_level_rank'] is num)
          ? (json['min_level_rank'] as num).toInt().clamp(1, 4)
          : 1,
      subject: (json['subject'] ?? json['categorie'] ?? 'Général').toString(),
      iconKey: (json['icon'] ?? 'game').toString(),
      colorHex: (json['color'] ?? '#2563EB').toString(),
      bundlePath: (json['bundle_path'] ?? '$rawId/bundle.json').toString(),
      titles: readLocalizedMap(json['titles'] ?? json['title'], rawId),
      descriptions: readLocalizedMap(
        json['descriptions'] ?? json['description'],
        '',
      ),
      basePoints: (json['base_points'] is num)
          ? (json['base_points'] as num).toInt().clamp(1, 1000)
          : 10,
      isInstalled: isInstalled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'engine': engine.wireKey,
        'version': version,
        'size_label': sizeLabel,
        'size_bytes': sizeBytes,
        'min_level_rank': minLevelRank,
        'subject': subject,
        'icon': iconKey,
        'color': colorHex,
        'bundle_path': bundlePath,
        'titles': titles,
        'descriptions': descriptions,
        'base_points': basePoints,
      };

  EduGameDefinition copyWith({bool? isInstalled}) {
    return EduGameDefinition(
      id: id,
      engine: engine,
      version: version,
      sizeLabel: sizeLabel,
      sizeBytes: sizeBytes,
      minLevelRank: minLevelRank,
      subject: subject,
      iconKey: iconKey,
      colorHex: colorHex,
      bundlePath: bundlePath,
      titles: titles,
      descriptions: descriptions,
      basePoints: basePoints,
      isInstalled: isInstalled ?? this.isInstalled,
    );
  }
}

/// Statistiques locales d'un jeu (et cumul global sans plafond journalier).
class EduGameStats {
  final int bestScore;
  final int totalPoints;
  final int playsCount;
  final DateTime? lastPlayedAt;

  const EduGameStats({
    this.bestScore = 0,
    this.totalPoints = 0,
    this.playsCount = 0,
    this.lastPlayedAt,
  });

  factory EduGameStats.fromJson(Map<String, dynamic> json) => EduGameStats(
        bestScore: (json['best_score'] as num?)?.toInt() ?? 0,
        totalPoints: (json['total_points'] as num?)?.toInt() ?? 0,
        playsCount: (json['plays_count'] as num?)?.toInt() ?? 0,
        lastPlayedAt: json['last_played_at'] is String
            ? DateTime.tryParse(json['last_played_at'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'best_score': bestScore,
        'total_points': totalPoints,
        'plays_count': playsCount,
        'last_played_at': lastPlayedAt?.toIso8601String(),
      };
}

/// Résultat d'une partie terminée (synchronisé vers Supabase sans plafond journalier).
class EduGameSessionResult {
  final String gameId;
  final EduGameEngine engine;
  final int levelRank;
  final int score;
  final int pointsEarned;
  final int durationSeconds;
  final bool won;
  final DateTime playedAt;

  const EduGameSessionResult({
    required this.gameId,
    required this.engine,
    required this.levelRank,
    required this.score,
    required this.pointsEarned,
    required this.durationSeconds,
    required this.won,
    required this.playedAt,
  });

  Map<String, dynamic> toJson() => {
        'game_id': gameId,
        'engine': engine.wireKey,
        'level_rank': levelRank,
        'score': score,
        'points_earned': pointsEarned,
        'duration_seconds': durationSeconds,
        'won': won,
        'played_at': playedAt.toUtc().toIso8601String(),
      };

  factory EduGameSessionResult.fromJson(Map<String, dynamic> json) =>
      EduGameSessionResult(
        gameId: (json['game_id'] ?? '').toString(),
        engine: EduGameEngine.fromWire(json['engine']?.toString()),
        levelRank: (json['level_rank'] as num?)?.toInt() ?? 1,
        score: (json['score'] as num?)?.toInt() ?? 0,
        pointsEarned: (json['points_earned'] as num?)?.toInt() ?? 0,
        durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
        won: json['won'] == true,
        playedAt: DateTime.tryParse((json['played_at'] ?? '').toString()) ??
            DateTime.now().toUtc(),
      );
}
