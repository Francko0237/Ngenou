import 'package:flutter_test/flutter_test.dart';
import 'package:ngenou/core/models/edu_game.dart';

void main() {
  group('GameLevelRank cumulative unlocking', () {
    test('resolves ranks accurately across grades, levels, and roles', () {
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: 'CM2', schoolLevel: 'primaire'),
        GameLevelRank.primaire,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: '6eme', schoolLevel: 'secondaire'),
        GameLevelRank.college,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: '3ème', schoolLevel: 'secondaire'),
        GameLevelRank.college,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: '1ere', schoolLevel: 'secondaire'),
        GameLevelRank.lycee,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: 'Terminale', schoolLevel: 'secondaire'),
        GameLevelRank.lycee,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: 'Licence 2', schoolLevel: 'superieur'),
        GameLevelRank.superieur,
      );
      expect(
        GameLevelRank.resolveUserRank(schoolGrade: 'CP', role: 'teacher'),
        GameLevelRank.superieur,
      );
      expect(
        GameLevelRank.resolveUserRank(role: 'admin'),
        GameLevelRank.superieur,
      );
      expect(
        GameLevelRank.resolveUserRank(),
        GameLevelRank.primaire,
      );
    });

    test('lower-level games stay unlocked for higher tiers, never vice versa', () {
      // Primaire sees only primaire
      expect(GameLevelRank.isUnlocked(userRank: 1, minLevelRank: 1), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 1, minLevelRank: 2), isFalse);
      expect(GameLevelRank.isUnlocked(userRank: 1, minLevelRank: 3), isFalse);
      expect(GameLevelRank.isUnlocked(userRank: 1, minLevelRank: 4), isFalse);

      // Collège sees primaire + collège
      expect(GameLevelRank.isUnlocked(userRank: 2, minLevelRank: 1), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 2, minLevelRank: 2), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 2, minLevelRank: 3), isFalse);
      expect(GameLevelRank.isUnlocked(userRank: 2, minLevelRank: 4), isFalse);

      // Lycée sees primaire + collège + lycée
      expect(GameLevelRank.isUnlocked(userRank: 3, minLevelRank: 1), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 3, minLevelRank: 2), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 3, minLevelRank: 3), isTrue);
      expect(GameLevelRank.isUnlocked(userRank: 3, minLevelRank: 4), isFalse);

      // Supérieur sees all tiers
      for (final r in GameLevelRank.all) {
        expect(GameLevelRank.isUnlocked(userRank: 4, minLevelRank: r), isTrue);
      }
    });
  });

  group('EduGameDefinition & session serialization', () {
    test('parses localized manifest entry and falls back cleanly', () {
      final game = EduGameDefinition.fromJson({
        'id': 'snake_primaire',
        'engine': 'snake_math',
        'version': '1.0.0',
        'min_level_rank': 1,
        'size_bytes': 1234,
        'size_label': '1 Ko',
        'titles': {'fr': 'Snake Calcul', 'en': 'Snake Math'},
        'descriptions': {'fr': 'Mange la bonne réponse'},
        'base_points': 12,
      });

      expect(game.engine, EduGameEngine.snakeMath);
      expect(game.titleFor('fr'), 'Snake Calcul');
      expect(game.titleFor('en'), 'Snake Math');
      expect(game.titleFor('de'), 'Snake Calcul'); // fallback fr
      expect(game.basePoints, 12);
      expect(game.bundlePath, 'snake_primaire/bundle.json');
    });

    test('round-trips session result without losing uncapped points', () {
      final original = EduGameSessionResult(
        gameId: 'game_2048_classic',
        engine: EduGameEngine.game2048,
        levelRank: 1,
        score: 2400,
        pointsEarned: 185,
        durationSeconds: 145,
        won: true,
        playedAt: DateTime.utc(2027, 1, 1, 4, 0),
      );
      final restored = EduGameSessionResult.fromJson(original.toJson());
      expect(restored.gameId, original.gameId);
      expect(restored.engine, original.engine);
      expect(restored.score, 2400);
      expect(restored.pointsEarned, 185);
      expect(restored.won, isTrue);
    });
  });
}
