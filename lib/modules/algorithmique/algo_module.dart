import 'package:material_ui/material_ui.dart';
import '../../core/models/matiere.dart';
import '../../core/models/notion.dart';
import '../../core/models/lecon.dart';
import '../../core/models/exercice.dart';
import '../../core/providers/locale_provider.dart';
import 'cours/algo_cours_data.dart';
import 'exercices/algo_exercices_data.dart';

class AlgoModule {
  static Matiere get matiere => Matiere(
    id: 'algo',
    nom: LocaleProvider.isEnglishGlobal ? 'Algorithms' : 'Algorithmique',
    description: LocaleProvider.isEnglishGlobal
        ? 'Learn the fundamentals of programming logic, from variables to loops and conditions.'
        : 'Apprenez les bases de la logique de programmation, des variables aux boucles et conditions.',
    icone: Icons.code_rounded,
    couleur: Colors.blue,
    isAvailable: true,
  );

  static List<Notion> get notions => AlgoCoursData.notions;
  
  static List<Lecon> getLeconsByNotion(String notionId) {
    return AlgoCoursData.lecons.where((l) => l.notionId == notionId).toList();
  }
  
  static List<Exercice> getExercicesByNotion(String notionId) {
    return AlgoExercicesData.exercices.where((e) => e.notionId == notionId).toList();
  }
}
