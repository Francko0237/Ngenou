import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngenou/core/utils/course_context_mapper.dart';

void main() {
  group('CourseContextMapper bundled SVGs', () {
    test('every declared bundledOutlineSvg exists and is non-empty on disk', () {
      expect(CourseContextMapper.bundledOutlineSvgs.length, 24);
      for (final assetPath in CourseContextMapper.bundledOutlineSvgs) {
        final file = File(assetPath);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Missing SVG asset on disk: $assetPath',
        );
        expect(
          file.lengthSync(),
          greaterThan(0),
          reason: 'Empty SVG asset on disk: $assetPath',
        );
      }
    });

    test('pubspec.yaml declares assets/icons/outline/ directory', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec.contains('- assets/icons/outline/'), isTrue);
    });
  });

  group('CourseContextMapper.resolveVisual multilingual detection', () {
    final cases = <String, String>{
      'Anglais': 'assets/icons/outline/language.svg',
      'English Grammar B2': 'assets/icons/outline/language.svg',
      'العربية الفصحى': 'assets/icons/outline/language.svg',
      'Mathématiques': 'assets/icons/outline/brain.svg',
      'गणित कक्षा 10': 'assets/icons/outline/brain.svg',
      '物理基礎': 'assets/icons/outline/flask.svg',
      'Biología Celular': 'assets/icons/outline/leaf.svg',
      'Geschichte Europas': 'assets/icons/outline/history.svg',
      'Python Bootcamp': 'assets/icons/outline/code.svg',
      'Droit constitutionnel': 'assets/icons/outline/scale.svg',
      'Musique et solfège': 'assets/icons/outline/music.svg',
      'Économie générale': 'assets/icons/outline/coin.svg',
      'Géographie mondiale': 'assets/icons/outline/world.svg',
      'Arts plastiques': 'assets/icons/outline/palette.svg',
      'Santé et nutrition': 'assets/icons/outline/heart.svg',
      'Philosophie moderne': 'assets/icons/outline/bulb.svg',
      'Module mystère XYZ': 'assets/icons/outline/book.svg',
    };

    for (final entry in cases.entries) {
      test('resolves "${entry.key}" -> ${entry.value}', () {
        final spec = CourseContextMapper.resolveVisual(entry.key);
        expect(spec.svgAsset, entry.value);
        expect(
          CourseContextMapper.bundledOutlineSvgs.contains(spec.svgAsset),
          isTrue,
        );
      });
    }

    test('uses IconData secondary fallback when title is generic', () {
      final spec = CourseContextMapper.resolveVisual(
        'Module 4',
        icon: Icons.music_note_rounded,
      );
      expect(spec.svgAsset, 'assets/icons/outline/music.svg');
      expect(
        CourseContextMapper.bundledOutlineSvgs.contains(spec.svgAsset),
        isTrue,
      );
    });
  });
}
