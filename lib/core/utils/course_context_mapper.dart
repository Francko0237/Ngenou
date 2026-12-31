import 'package:material_ui/material_ui.dart';

/// Spécification visuelle résolue automatiquement pour un cours ou une matière.
class CourseVisualSpec {
  final String svgAsset;
  final IconData fallbackIcon;
  final Color suggestedColor;

  const CourseVisualSpec({
    required this.svgAsset,
    required this.fallbackIcon,
    required this.suggestedColor,
  });
}

/// Utilitaire pour mapper les contextes de cours vers des icônes et couleurs adaptées
class CourseContextMapper {
  /// Ensemble exact des 24 icônes SVG embarquées sous `assets/icons/outline/`.
  static const Set<String> bundledOutlineSvgs = {
    'assets/icons/outline/alert-triangle.svg',
    'assets/icons/outline/bookmark.svg',
    'assets/icons/outline/book.svg',
    'assets/icons/outline/brain.svg',
    'assets/icons/outline/bulb.svg',
    'assets/icons/outline/checklist.svg',
    'assets/icons/outline/code.svg',
    'assets/icons/outline/coin.svg',
    'assets/icons/outline/flask.svg',
    'assets/icons/outline/heart.svg',
    'assets/icons/outline/history.svg',
    'assets/icons/outline/info-circle.svg',
    'assets/icons/outline/language.svg',
    'assets/icons/outline/leaf.svg',
    'assets/icons/outline/music.svg',
    'assets/icons/outline/notes.svg',
    'assets/icons/outline/palette.svg',
    'assets/icons/outline/puzzle.svg',
    'assets/icons/outline/rocket.svg',
    'assets/icons/outline/scale.svg',
    'assets/icons/outline/school.svg',
    'assets/icons/outline/star.svg',
    'assets/icons/outline/target.svg',
    'assets/icons/outline/world.svg',
  };

  /// Retourne l'icône appropriée selon le contexte du cours
  static IconData getIconForContext(String? contexte) {
    switch (contexte?.toLowerCase()) {
      case 'informatique':
        return Icons.computer_rounded;
      case 'code':
        return Icons.code_rounded;
      case 'droit':
        return Icons.gavel_rounded;
      case 'math':
      case 'mathematiques':
        return Icons.calculate_rounded;
      case 'science':
        return Icons.science_rounded;
      case 'histoire':
        return Icons.history_edu_rounded;
      case 'langue':
      case 'litterature':
        return Icons.translate_rounded;
      case 'economie':
      case 'finance':
        return Icons.trending_up_rounded;
      case 'art':
        return Icons.palette_rounded;
      case 'sante':
      case 'medecine':
        return Icons.local_hospital_rounded;
      case 'geographie':
        return Icons.public_rounded;
      case 'philosophie':
        return Icons.psychology_rounded;
      case 'physique':
        return Icons.bolt_rounded;
      case 'chimie':
        return Icons.science_rounded;
      case 'biologie':
        return Icons.eco_rounded;
      case 'musique':
        return Icons.music_note_rounded;
      case 'sport':
        return Icons.sports_rounded;
      case 'cuisine':
        return Icons.restaurant_rounded;
      case 'psychologie':
        return Icons.psychology_alt_rounded;
      default:
        return Icons.menu_book_rounded;
    }
  }

  /// Retourne la couleur thématique appropriée selon le contexte du cours
  static Color getColorForContext(String? contexte) {
    switch (contexte?.toLowerCase()) {
      case 'informatique':
        return const Color(0xFF3498DB); // Bleu tech
      case 'code':
        return const Color(0xFF2ECC71); // Vert code
      case 'droit':
        return const Color(0xFF8E44AD); // Violet justice
      case 'math':
      case 'mathematiques':
        return const Color(0xFFE67E22); // Orange math
      case 'science':
        return const Color(0xFF1ABC9C); // Turquoise science
      case 'histoire':
        return const Color(0xFFC0392B); // Rouge histoire
      case 'langue':
      case 'litterature':
        return const Color(0xFF9B59B6); // Violet langue
      case 'economie':
      case 'finance':
        return const Color(0xFF27AE60); // Vert finance
      case 'art':
        return const Color(0xFFE91E63); // Rose art
      case 'sante':
      case 'medecine':
        return const Color(0xFFFF5722); // Orange santé
      case 'geographie':
        return const Color(0xFF00BCD4); // Cyan géo
      case 'philosophie':
        return const Color(0xFF673AB7); // Deep purple philo
      case 'physique':
        return const Color(0xFF3F51B5); // Indigo physique
      case 'chimie':
        return const Color(0xFF00E676); // Vert chimie
      case 'biologie':
        return const Color(0xFF4CAF50); // Vert nature
      case 'musique':
        return const Color(0xFFFF9800); // Orange musique
      case 'sport':
        return const Color(0xFFFF5722); // Rouge sport
      case 'cuisine':
        return const Color(0xFFFF7043); // Corail cuisine
      case 'psychologie':
        return const Color(0xFF795548); // Marron psycho
      default:
        return const Color(0xFF607D8B); // Bleu gris par défaut
    }
  }

  /// Retourne le label d'affichage du contexte
  static String getLabelForContext(String? contexte) {
    switch (contexte?.toLowerCase()) {
      case 'informatique':
        return 'Informatique';
      case 'code':
        return 'Programmation';
      case 'droit':
        return 'Droit';
      case 'math':
      case 'mathematiques':
        return 'Mathématiques';
      case 'science':
        return 'Sciences';
      case 'histoire':
        return 'Histoire';
      case 'langue':
        return 'Langues';
      case 'litterature':
        return 'Littérature';
      case 'economie':
        return 'Économie';
      case 'finance':
        return 'Finance';
      case 'art':
        return 'Arts';
      case 'sante':
        return 'Santé';
      case 'medecine':
        return 'Médecine';
      case 'geographie':
        return 'Géographie';
      case 'philosophie':
        return 'Philosophie';
      case 'physique':
        return 'Physique';
      case 'chimie':
        return 'Chimie';
      case 'biologie':
        return 'Biologie';
      case 'musique':
        return 'Musique';
      case 'sport':
        return 'Sport';
      case 'cuisine':
        return 'Cuisine';
      case 'psychologie':
        return 'Psychologie';
      default:
        return 'Général';
    }
  }

  /// Retourne une liste de tous les contextes disponibles
  static List<String> getAllContexts() {
    return [
      'informatique',
      'code',
      'droit',
      'math',
      'science',
      'histoire',
      'langue',
      'economie',
      'art',
      'sante',
      'geographie',
      'philosophie',
      'physique',
      'chimie',
      'biologie',
      'musique',
      'sport',
      'cuisine',
      'psychologie',
    ];
  }

  /// Normalise le texte pour la détection de mots-clés (minuscules + accents latins courants).
  static String _normalize(String input) {
    final lower = input.toLowerCase();
    const replacements = {
      'à': 'a',
      'â': 'a',
      'ä': 'a',
      'á': 'a',
      'ã': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'î': 'i',
      'ï': 'i',
      'í': 'i',
      'ô': 'o',
      'ö': 'o',
      'ó': 'o',
      'õ': 'o',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ú': 'u',
      'ç': 'c',
      'ñ': 'n',
      'ß': 'ss',
    };
    final sb = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      sb.write(replacements[ch] ?? ch);
    }
    return sb.toString();
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }

  /// Résout automatiquement l'icône SVG, l'icône Material de secours et la couleur
  /// suggérée pour un cours à partir de son titre, de sa matière et/ou de son icône.
  /// Garantit que `svgAsset` est toujours dans [bundledOutlineSvgs].
  static CourseVisualSpec resolveVisual(
    String titre, {
    String? matiereNom,
    IconData? icon,
    Color? couleur,
  }) {
    final combined = _normalize('${matiereNom ?? ''} $titre').trim();

    // 1. Informatique / Programmation / IA
    if (_matchesAny(combined, const [
      'code',
      'coding',
      'algo',
      'dev ',
      'developp',
      'program',
      'python',
      'dart',
      'flutter',
      'javascript',
      'java ',
      'html',
      'css',
      'sql',
      'web',
      'computer',
      'ordi',
      'systeme',
      'reseau',
      'network',
      'informatique',
      'cyber',
      'software',
      'logiciel',
      'base de donne',
      'database',
      'data science',
      'machine learning',
      'intelligence artificielle',
      'informatica',
      'informatik',
      'برمجة',
      'حاسوب',
      'معلوماتية',
      'प्रोग्राम',
      'कंप्यूटर',
      '编程',
      '计算机',
      '信息',
      '软件',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/code.svg',
        fallbackIcon: Icons.code_rounded,
        suggestedColor: couleur ?? const Color(0xFF2563EB),
      );
    }

    // 2. Astronomie / Espace
    if (_matchesAny(combined, const [
      'astronomi',
      'astro',
      'espace',
      'space',
      'planete',
      'galaxie',
      'univers',
      'fusee',
      'rocket',
      'cosmolog',
      'raumfahrt',
      'فلك',
      'فضاء',
      'खगोल',
      'अंतरिक्ष',
      '天文',
      '航天',
      '宇宙',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/rocket.svg',
        fallbackIcon: Icons.rocket_launch_rounded,
        suggestedColor: couleur ?? const Color(0xFF4F46E5),
      );
    }

    // 3. Langues & Littérature (FR/EN/ES/DE/AR/HI/PT/ZH)
    if (_matchesAny(combined, const [
      'langue',
      'language',
      'anglais',
      'english',
      'francais',
      'french',
      'espagnol',
      'spanish',
      'espanol',
      'allemand',
      'german',
      'deutsch',
      'arabe',
      'arabic',
      'chinois',
      'chinese',
      'mandarin',
      'portugais',
      'portuguese',
      'portugues',
      'hindi',
      'italien',
      'italian',
      'japonais',
      'japanese',
      'latin',
      'grec',
      'traduction',
      'translation',
      'grammaire',
      'grammar',
      'vocabulaire',
      'vocabulary',
      'orthographe',
      'conjugaison',
      'linguistique',
      'litterature',
      'literature',
      'literatura',
      'literatur',
      'poesie',
      'roman ',
      'dialecte',
      'idiom',
      'sprach',
      'englisch',
      'franzosisch',
      'لغة',
      'عربي',
      'انجليزي',
      'فرنسي',
      'ادب',
      'भाषा',
      'हिंदी',
      'अंग्रेजी',
      'साहित्य',
      '英语',
      '法语',
      '语文',
      '语言',
      '文学',
      '西班牙语',
      '德语',
      '阿拉伯语',
      '葡萄牙语',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/language.svg',
        fallbackIcon: Icons.translate_rounded,
        suggestedColor: couleur ?? const Color(0xFF7C3AED),
      );
    }

    // 4. Mathématiques / Calcul / Statistiques
    if (_matchesAny(combined, const [
      'math',
      'matemat',
      'calcul',
      'algebre',
      'algebra',
      'geometr',
      'trigon',
      'probabilit',
      'statisti',
      'arithmet',
      'equation',
      'analyse numerique',
      'logarithm',
      'matrice',
      'mathematik',
      'rechnung',
      'رياضيات',
      'جبر',
      'هندسة',
      'احصاء',
      'गणित',
      'बीजगणित',
      'ज्यामिति',
      '数学',
      '代数',
      '几何',
      '统计',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/brain.svg',
        fallbackIcon: Icons.calculate_rounded,
        suggestedColor: couleur ?? const Color(0xFFEA580C),
      );
    }

    // 5. Physique / Chimie / Sciences
    if (_matchesAny(combined, const [
      'physique',
      'physics',
      'fisica',
      'physik',
      'chimie',
      'chemistry',
      'quimica',
      'chemie',
      'science',
      'ciencia',
      'wissenschaft',
      'labo',
      'optique',
      'mecanique',
      'electr',
      'magnetis',
      'thermodyn',
      'quantique',
      'atome',
      'molecule',
      'reaction chimique',
      'فيزياء',
      'كيمياء',
      'علوم',
      'विज्ञान',
      'भौतिक',
      'रसायन',
      '物理',
      '化学',
      '科学',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/flask.svg',
        fallbackIcon: Icons.science_rounded,
        suggestedColor: couleur ?? const Color(0xFF0D9488),
      );
    }

    // 6. Biologie / SVT / Nature / Écologie / Agriculture
    if (_matchesAny(combined, const [
      'bio',
      'svt',
      'plante',
      'botan',
      'zoolog',
      'agri',
      'agro',
      'elevage',
      'ecolog',
      'nature',
      'environn',
      'geneti',
      'cellul',
      'anatom',
      'geolog',
      'umwelt',
      'natur',
      'احياء',
      'نبات',
      'بيئة',
      'زراعة',
      'जीव',
      'पर्यावरण',
      'वनस्पति',
      'कृषि',
      '生物',
      '生态',
      '自然',
      '农业',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/leaf.svg',
        fallbackIcon: Icons.eco_rounded,
        suggestedColor: couleur ?? const Color(0xFF16A34A),
      );
    }

    // 7. Droit / Justice / Éducation civique
    if (_matchesAny(combined, const [
      'droit',
      'law',
      'legal',
      'loi',
      'justice',
      'jurid',
      'constitut',
      'civique',
      'citoyen',
      'emc',
      'derecho',
      'direito',
      'recht',
      'gesetz',
      'قانون',
      'حقوق',
      'مدني',
      'कानून',
      'विधि',
      'नागरिक',
      '法律',
      '法学',
      '公民',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/scale.svg',
        fallbackIcon: Icons.gavel_rounded,
        suggestedColor: couleur ?? const Color(0xFF7E22CE),
      );
    }

    // 8. Santé / Médecine / Sport / EPS
    if (_matchesAny(combined, const [
      'sante',
      'health',
      'salud',
      'saude',
      'gesund',
      'medecin',
      'medicin',
      'medizin',
      'infirmier',
      'pharmaci',
      'nutriti',
      'sport',
      'eps',
      'fitness',
      'secour',
      'biomed',
      'صحة',
      'طب',
      'رياضة',
      'स्वास्थ्य',
      'चिकित्सा',
      'खेल',
      '医学',
      '健康',
      '体育',
      '护理',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/heart.svg',
        fallbackIcon: Icons.favorite_rounded,
        suggestedColor: couleur ?? const Color(0xFFDC2626),
      );
    }

    // 9. Histoire / Civilisations / Archéologie
    if (_matchesAny(combined, const [
      'histoire',
      'history',
      'historia',
      'geschicht',
      'civilis',
      'archeolog',
      'antiquite',
      'moyen age',
      'revolution',
      'patrimoine',
      'تاريخ',
      'حضارة',
      'इतिहास',
      'सभ्यता',
      '历史',
      '考古',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/history.svg',
        fallbackIcon: Icons.history_edu_rounded,
        suggestedColor: couleur ?? const Color(0xFFB45309),
      );
    }

    // 10. Géographie / Monde / Terre
    if (_matchesAny(combined, const [
      'geo',
      'terre',
      'earth',
      'monde',
      'world',
      'mundo',
      'welt',
      'erdkunde',
      'carto',
      'climat',
      'continent',
      'urbanism',
      'جغرافيا',
      'ارض',
      'भूगोल',
      'पृथ्वी',
      '地理',
      '世界',
      '地球',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/world.svg',
        fallbackIcon: Icons.public_rounded,
        suggestedColor: couleur ?? const Color(0xFF0284C7),
      );
    }

    // 11. Arts / Dessin / Peinture / Design / Architecture
    if (_matchesAny(combined, const [
      'art',
      'arte',
      'kunst',
      'dessin',
      'drawing',
      'peinture',
      'paint',
      'design',
      'graphis',
      'architect',
      'sculpt',
      'photo',
      'cinema',
      'theatre',
      'plastique',
      'فن',
      'رسم',
      'تصميم',
      'कला',
      'चित्र',
      'डिजाइन',
      '艺术',
      '美术',
      '绘画',
      '设计',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/palette.svg',
        fallbackIcon: Icons.palette_rounded,
        suggestedColor: couleur ?? const Color(0xFFDB2777),
      );
    }

    // 12. Musique
    if (_matchesAny(combined, const [
      'musique',
      'music',
      'musica',
      'musik',
      'piano',
      'guitare',
      'guitar',
      'solfege',
      'chant',
      'rythme',
      'violon',
      'موسيقى',
      'संगीत',
      '音乐',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/music.svg',
        fallbackIcon: Icons.music_note_rounded,
        suggestedColor: couleur ?? const Color(0xFFD97706),
      );
    }

    // 13. Économie / Finance / Gestion / Business
    if (_matchesAny(combined, const [
      'argent',
      'finance',
      'finanz',
      'econom',
      'wirtschaft',
      'compta',
      'account',
      'business',
      'marketing',
      'gestion',
      'management',
      'banque',
      'bank',
      'commerce',
      'entrepren',
      'bourse',
      'invest',
      'fiscal',
      'اقتصاد',
      'مالية',
      'محاسبة',
      'تجارة',
      'अर्थशास्त्र',
      'वित्त',
      'व्यापार',
      '经济',
      '金融',
      '会计',
      '管理',
      '商业',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/coin.svg',
        fallbackIcon: Icons.trending_up_rounded,
        suggestedColor: couleur ?? const Color(0xFF059669),
      );
    }

    // 14. Philosophie / Psychologie / Sociologie / Éthique
    if (_matchesAny(combined, const [
      'philo',
      'psycho',
      'sociolog',
      'ethique',
      'morale',
      'logique',
      'pensée',
      'pensee',
      'sagesse',
      'filosof',
      'psicolog',
      'فلسفة',
      'نفس',
      'اجتماع',
      'दर्शन',
      'मनोविज्ञान',
      'समाजशास्त्र',
      '哲学',
      '心理',
      '社会学',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/bulb.svg',
        fallbackIcon: Icons.psychology_rounded,
        suggestedColor: couleur ?? const Color(0xFF6366F1),
      );
    }

    // 15. Examens / Révision / Quiz / Concours
    if (_matchesAny(combined, const [
      'exam',
      'bac',
      'brevet',
      'bepc',
      'concours',
      'revision',
      'quiz',
      'qcm',
      'exercice',
      'prep',
      'epreuve',
      'test ',
      'objectifs',
      'امتحان',
      'مراجعة',
      'परीक्षा',
      '考试',
      '复习',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/target.svg',
        fallbackIcon: Icons.track_changes_rounded,
        suggestedColor: couleur ?? const Color(0xFF0EA5E9),
      );
    }

    // 16. Notes / Rédaction / Méthodologie
    if (_matchesAny(combined, const [
      'note',
      'methode',
      'redaction',
      'dissertation',
      'essay',
      'ecriture',
      'writing',
      'resume',
      'synthese',
      'fiche',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/notes.svg',
        fallbackIcon: Icons.edit_note_rounded,
        suggestedColor: couleur ?? const Color(0xFF3B82F6),
      );
    }

    // 17. Scolaire / Éducation / Général académique
    if (_matchesAny(combined, const [
      'ecole',
      'school',
      'scolaire',
      'education',
      'pedagog',
      'didact',
      'academ',
      'classe',
      'مدرسة',
      'تعليم',
      'शिक्षा',
      '学校',
      '教育',
    ])) {
      return CourseVisualSpec(
        svgAsset: 'assets/icons/outline/school.svg',
        fallbackIcon: Icons.school_rounded,
        suggestedColor: couleur ?? const Color(0xFF3B82F6),
      );
    }

    // 18. Repli secondaire basé sur l'icône Material fournie
    if (icon != null) {
      final fromIcon = _svgForMaterialIcon(icon);
      if (fromIcon != null) {
        return CourseVisualSpec(
          svgAsset: fromIcon,
          fallbackIcon: icon,
          suggestedColor: couleur ?? const Color(0xFF3B82F6),
        );
      }
    }

    // 19. Repli universel garanti
    return CourseVisualSpec(
      svgAsset: 'assets/icons/outline/book.svg',
      fallbackIcon: icon ?? Icons.menu_book_rounded,
      suggestedColor: couleur ?? const Color(0xFF3B82F6),
    );
  }

  static String? _svgForMaterialIcon(IconData icon) {
    final code = icon.codePoint;
    if (code == Icons.calculate_rounded.codePoint ||
        code == Icons.calculate.codePoint ||
        code == Icons.functions_rounded.codePoint) {
      return 'assets/icons/outline/brain.svg';
    }
    if (code == Icons.science_rounded.codePoint ||
        code == Icons.science.codePoint ||
        code == Icons.biotech_rounded.codePoint ||
        code == Icons.bolt_rounded.codePoint) {
      return 'assets/icons/outline/flask.svg';
    }
    if (code == Icons.code_rounded.codePoint ||
        code == Icons.code.codePoint ||
        code == Icons.computer_rounded.codePoint ||
        code == Icons.computer.codePoint ||
        code == Icons.terminal_rounded.codePoint) {
      return 'assets/icons/outline/code.svg';
    }
    if (code == Icons.translate_rounded.codePoint ||
        code == Icons.translate.codePoint ||
        code == Icons.language_rounded.codePoint ||
        code == Icons.language.codePoint ||
        code == Icons.abc_rounded.codePoint) {
      return 'assets/icons/outline/language.svg';
    }
    if (code == Icons.history_edu_rounded.codePoint ||
        code == Icons.history_edu.codePoint ||
        code == Icons.history_rounded.codePoint) {
      return 'assets/icons/outline/history.svg';
    }
    if (code == Icons.public_rounded.codePoint ||
        code == Icons.public.codePoint ||
        code == Icons.explore_rounded.codePoint) {
      return 'assets/icons/outline/world.svg';
    }
    if (code == Icons.palette_rounded.codePoint ||
        code == Icons.palette.codePoint ||
        code == Icons.brush_rounded.codePoint) {
      return 'assets/icons/outline/palette.svg';
    }
    if (code == Icons.music_note_rounded.codePoint ||
        code == Icons.music_note.codePoint) {
      return 'assets/icons/outline/music.svg';
    }
    if (code == Icons.gavel_rounded.codePoint ||
        code == Icons.gavel.codePoint ||
        code == Icons.balance_rounded.codePoint) {
      return 'assets/icons/outline/scale.svg';
    }
    if (code == Icons.eco_rounded.codePoint ||
        code == Icons.eco.codePoint ||
        code == Icons.nature_rounded.codePoint) {
      return 'assets/icons/outline/leaf.svg';
    }
    if (code == Icons.trending_up_rounded.codePoint ||
        code == Icons.trending_up.codePoint ||
        code == Icons.attach_money_rounded.codePoint ||
        code == Icons.account_balance_rounded.codePoint) {
      return 'assets/icons/outline/coin.svg';
    }
    if (code == Icons.psychology_rounded.codePoint ||
        code == Icons.psychology_alt_rounded.codePoint ||
        code == Icons.lightbulb_rounded.codePoint ||
        code == Icons.lightbulb_outline_rounded.codePoint) {
      return 'assets/icons/outline/bulb.svg';
    }
    if (code == Icons.favorite_rounded.codePoint ||
        code == Icons.local_hospital_rounded.codePoint ||
        code == Icons.sports_rounded.codePoint) {
      return 'assets/icons/outline/heart.svg';
    }
    if (code == Icons.school_rounded.codePoint ||
        code == Icons.school.codePoint) {
      return 'assets/icons/outline/school.svg';
    }
    if (code == Icons.rocket_launch_rounded.codePoint ||
        code == Icons.rocket_rounded.codePoint) {
      return 'assets/icons/outline/rocket.svg';
    }
    if (code == Icons.quiz_rounded.codePoint ||
        code == Icons.track_changes_rounded.codePoint) {
      return 'assets/icons/outline/target.svg';
    }
    if (code == Icons.checklist_rounded.codePoint) {
      return 'assets/icons/outline/checklist.svg';
    }
    if (code == Icons.edit_note_rounded.codePoint) {
      return 'assets/icons/outline/notes.svg';
    }
    if (code == Icons.extension_rounded.codePoint) {
      return 'assets/icons/outline/puzzle.svg';
    }
    if (code == Icons.star_rounded.codePoint) {
      return 'assets/icons/outline/star.svg';
    }
    return null;
  }

  /// Retourne le chemin de l'icône SVG adaptée pour le cours en fallback
  static String getSvgForCourse(String titre, [IconData? icon]) {
    return resolveVisual(titre, icon: icon).svgAsset;
  }
}
