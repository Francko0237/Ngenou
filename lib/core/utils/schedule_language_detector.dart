const _enScheduleTerms = <String>[
  'my study schedule',
  'study schedule',
  'study session',
  'free time',
  'breakfast',
  'lunch',
  'dinner',
  'sleep',
  'restorative',
  'break',
  'commute',
  'morning',
  'evening',
  'afternoon',
  'weekend',
  'wind-down',
  'bedtime',
  'homework',
  'review',
  'relaxing',
  'routine',
  'workout',
  'family',
  'shows',
  'prep',
  'classes',
];

const _frScheduleTerms = <String>[
  'mon emploi du temps',
  'emploi du temps',
  'petit-déjeuner',
  'petit dejeuner',
  'déjeuner',
  'dejeuner',
  'dîner',
  'diner',
  'sommeil',
  'pause',
  'révision',
  'réviser',
  'matin',
  'soir',
  'soirée',
  'après-midi',
  'détente',
  'repos',
  'trajet',
  'devoirs',
  'cours',
  'séance',
  'semaine',
  'coucher',
  'réveil',
  'repas',
];

/// Détecte la langue probable du contenu d'un emploi du temps ('en', 'fr' ou null).
String? detectScheduleContentLanguage(
  String title,
  Iterable<String> taskTitles,
) {
  final text = [title, ...taskTitles].join(' ').toLowerCase();
  var enScore = 0;
  var frScore = 0;

  for (final term in _enScheduleTerms) {
    final pattern = RegExp(
      '(?<![a-zà-ÿ])${RegExp.escape(term)}(?![a-zà-ÿ])',
    );
    enScore += pattern.allMatches(text).length;
  }

  for (final term in _frScheduleTerms) {
    final pattern = RegExp(
      '(?<![a-zà-ÿ])${RegExp.escape(term)}(?![a-zà-ÿ])',
    );
    frScore += pattern.allMatches(text).length;
  }

  final diacriticsCount = RegExp(r'[éèêëàâçùûôîïœ]').allMatches(text).length;
  if (diacriticsCount >= 2) {
    frScore += 1;
  }

  if (enScore >= 2 && enScore >= frScore * 2) return 'en';
  if (frScore >= 2 && frScore >= enScore * 2) return 'fr';
  return null;
}
