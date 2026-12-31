import '../models/custom_course_package.dart';
import '../providers/locale_provider.dart';

class CoursePromptBuilder {
  /// Dispatch vers 3 prompts entièrement distincts selon l'objectif pédagogique :
  /// - `revision`      : Frappe chirurgicale (flashcards Q/R, zéro verbiage, pièges d'examen)
  /// - `culture`       : Immersion & naturel (narration, anecdotes, curiosité)
  /// - `comprehension` : Comprendre de A à Z (pédagogie guidée complète, analogies, code commenté)
  static String build(CourseWizardInput input) {
    switch (input.objectif) {
      case 'revision':
        return _buildRevisionPrompt(input);
      case 'culture':
        return _buildCulturePrompt(input);
      default:
        return _buildComprehensionPrompt(input);
    }
  }

  // ── Calibration stricte du cycle / niveau et de la classe ──────────────────

  static String _buildLevelAndClassCalibration(
    CourseWizardInput input,
    bool isFr,
  ) {
    final cycle = (input.schoolLevel ?? '').trim().toLowerCase();
    final classe = (input.classe ?? '').trim();
    final classeLower = classe.toLowerCase();

    final String profileGuide;
    if (cycle == 'primaire' ||
        const ['sil', 'cp', 'ce1', 'ce2', 'cm1', 'cm2'].contains(classeLower)) {
      profileGuide = isFr
          ? 'PRIMAIRE (${classe.isNotEmpty ? classe : "6-11 ans"}) : vocabulaire très simple et imagé, phrases courtes (max 12-15 mots), exemples concrets de la vie d’un enfant (jeux, école, fruits, maison, billes). INTERDIT : jargon académique, formules abstraites, théories complexes ou concepts de collège/lycée.'
          : 'PRIMARY SCHOOL (${classe.isNotEmpty ? classe : "ages 6-11"}): very simple, vivid vocabulary, short sentences (max 12-15 words), concrete everyday examples a child knows (games, school, fruit, home). FORBIDDEN: academic jargon, abstract formulas, middle/high school concepts.';
    } else if (cycle == 'superieur' ||
        classeLower.contains('licence') ||
        classeLower.contains('master') ||
        classeLower.contains('bts') ||
        classeLower.contains('dut') ||
        classeLower.contains('ing')) {
      profileGuide = isFr
          ? 'ENSEIGNEMENT SUPÉRIEUR (${classe.isNotEmpty ? classe : "Université / Licence / Master"}) : rigueur académique, terminologie technique exacte, nuances théoriques, raisonnement analytique et critique, cas pratiques professionnels ou scientifiques. INTERDIT : ton enfantin ou vulgarisation superficielle.'
          : 'HIGHER EDUCATION (${classe.isNotEmpty ? classe : "University / Bachelor / Master"}): academic rigor, exact technical terminology, theoretical nuance, analytical and critical reasoning, professional or scientific case studies. FORBIDDEN: childish tone or overly superficial simplifications.';
    } else if (const ['2nde', '1ère', '1ere', 'terminale', 'tle']
        .contains(classeLower)) {
      profileGuide = isFr
          ? 'LYCÉE (${classe.isNotEmpty ? classe : "2nde à Terminale"}) : précision méthodologique, vocabulaire rigoureux de niveau Baccalauréat, démonstrations/justifications structurées, attendus d’examen et pièges classiques de copie.'
          : 'HIGH SCHOOL (${classe.isNotEmpty ? classe : "Grades 10-12"}): methodological precision, rigorous exam-level vocabulary, structured reasoning/proofs, grading expectations, and classic exam pitfalls.';
    } else {
      profileGuide = isFr
          ? 'COLLÈGE (${classe.isNotEmpty ? classe : "6ème à 3ème"}) : ton clair, bienveillant et structuré, vocabulaire précis mais toujours expliqué à sa première apparition, exemples concrets du quotidien d’un ado, progression douce vers les attendus du Brevet.'
          : 'MIDDLE SCHOOL (${classe.isNotEmpty ? classe : "Grades 6-9"}): clear, encouraging, structured tone, precise vocabulary always explained on first use, relatable everyday examples, gentle progression toward exam readiness.';
    }

    final targetNiveauLine = input.niveau.trim().isEmpty
        ? (isFr
              ? 'Progression interne des notions (notion.niveau) : "debutant" → "intermediaire" → "avance" (en restant STRICTEMENT dans le plafond de difficulté de ${classe.isNotEmpty ? classe : cycle.isNotEmpty ? cycle : "la classe cible"}).'
              : 'Internal progression of notions (notion.niveau): "debutant" -> "intermediaire" -> "avance" (staying STRICTLY within the difficulty ceiling of ${classe.isNotEmpty ? classe : cycle.isNotEmpty ? cycle : "the target class"}).')
        : (isFr
              ? 'Difficulté ciblée : "${input.niveau}" appliquée aux notions (notion.niveau), tout en respectant STRICTEMENT le niveau scolaire réel (${classe.isNotEmpty ? classe : cycle}).'
              : 'Target difficulty: "${input.niveau}" applied to notions (notion.niveau), while STRICTLY respecting the actual grade level (${classe.isNotEmpty ? classe : cycle}).');

    return isFr
        ? '''CALIBRATION OBLIGATOIRE DU NIVEAU (CRITIQUE) :
- Cycle déclaré : ${cycle.isNotEmpty ? cycle.toUpperCase() : "NON PRÉCISÉ"} | Classe exacte : ${classe.isNotEmpty ? classe : "NON PRÉCISÉE"}
- $profileGuide
- $targetNiveauLine
- Ne dépasse JAMAIS et ne sous-estime JAMAIS les connaissances attendues dans cette classe précise.'''
        : '''MANDATORY LEVEL CALIBRATION (CRITICAL):
- Declared cycle: ${cycle.isNotEmpty ? cycle.toUpperCase() : "UNSPECIFIED"} | Exact grade/class: ${classe.isNotEmpty ? classe : "UNSPECIFIED"}
- $profileGuide
- $targetNiveauLine
- NEVER exceed and NEVER underestimate the knowledge expected in this exact grade.''';
  }

  static String _commonHeaderRules(CourseWizardInput input, bool isFr) {
    final terminalNote = input.enableTerminal
        ? (isFr
              ? 'Autoriser des exercices type "editeur" (pseudo-code algorithmique avec codeInitial).'
              : 'Allow "editeur" exercises (algorithmic pseudo-code with codeInitial).')
        : (isFr
              ? 'INTERDIT : type "editeur". Utiliser uniquement des QCM ("qcm").'
              : 'FORBIDDEN: "editeur" type. Use only "qcm".');

    final durationInstruction = input.durationMinutes != null
        ? (isFr
              ? 'Utilise EXACTEMENT la valeur ${input.durationMinutes} pour "matiere.durationMinutes".'
              : 'Use EXACTLY ${input.durationMinutes} for "matiere.durationMinutes".')
        : (isFr
              ? 'Estime la durée réaliste en minutes (entier, typiquement 30-90 en révision, 60-240 en compréhension/culture) pour "matiere.durationMinutes".'
              : 'Estimate realistic duration in minutes (integer, typically 30-90 for revision, 60-240 for comprehension/culture) for "matiere.durationMinutes".');

    if (isFr) {
      return '''# CONSIGNES TECHNIQUES ABSOLUES
1. Réponds avec UN SEUL objet JSON brut. Pas de markdown, pas de ```json, pas de texte avant/après.
2. Respecte EXACTEMENT le schéma et les noms de champs (casse sensible).
3. Tous les `id` doivent être uniques (snake_case ou camelCase).
4. `matiere.id` DOIT être exactement : "${input.matiereId}".
5. $terminalNote
6. $durationInstruction
7. Langue de TOUT le contenu : FRANÇAIS.
8. INTERDIT : exercices de type "qro". Uniquement des "qcm" (2 à 4 options, `bonneReponseIndex` 0-based).
9. SYNTAXE JSON CRITIQUE :
   - Échappe tout guillemet double interne avec `\\"` (préfère les guillemets français « ... » ou apostrophes '...').
   - Écris les sauts de ligne sous forme `\\n`.
   - Aucune virgule finale (trailing comma) dans les tableaux/objets.''';
    }

    final langOpt = LocaleProvider.optionFor(input.langue);
    return '''# ABSOLUTE TECHNICAL RULES
1. Reply with ONE raw JSON object only. No markdown, no ```json, no text before/after.
2. Follow EXACTLY the schema and field names (case-sensitive).
3. All `id` values must be unique.
4. `matiere.id` MUST be exactly: "${input.matiereId}".
5. $terminalNote
6. $durationInstruction
7. LANGUAGE: ALL content (titles, lessons, flashcards, questions, options, explanations) MUST be written in ${langOpt.englishName} (${langOpt.nativeName}).
8. FORBIDDEN: "qro" exercises. Use ONLY "qcm" (2-4 options, 0-based `bonneReponseIndex`).
9. CRITICAL JSON SYNTAX:
   - Escape internal double quotes as `\\"` (prefer single quotes '...' instead).
   - Write newlines as `\\n`.
   - Zero trailing commas in arrays/objects.''';
  }

  static String _commonSharedBlocks(CourseWizardInput input, bool isFr) {
    final chapitresBlock = input.chapitres.isEmpty
        ? (isFr
              ? 'Aucun chapitre imposé : conçois un plan cohérent et ciblé selon le titre, la description, l’objectif et la classe.'
              : 'No chapters specified: design a coherent, targeted plan from the title, description, goal, and grade.')
        : (isFr
              ? 'Utilise EXACTEMENT ces chapitres (notions), dans cet ordre :\n${input.chapitres.map((c) => '- $c').join('\n')}'
              : 'Use EXACTLY these chapters (notions), in this order:\n${input.chapitres.map((c) => '- $c').join('\n')}');

    final docsBlock = input.hasDocuments
        ? (isFr
              ? '''# DOCUMENTS DE RÉFÉRENCE (OCR)
Texte issu d’une numérisation OCR (tolère d’éventuelles coquilles et extrais les concepts clés) :
---
${input.documentsText.isEmpty ? '(aucun extrait fourni — appuie-toi sur le titre et la description)' : input.documentsText}
---'''
              : '''# REFERENCE DOCUMENTS (OCR)
Text extracted via OCR (tolerate minor typos and extract key concepts):
---
${input.documentsText.isEmpty ? '(no excerpt provided — rely on title and description)' : input.documentsText}
---''')
        : '';

    final extensionBlock = (input.selectedExtensionPrompt != null &&
            input.selectedExtensionPrompt!.trim().isNotEmpty)
        ? (isFr
              ? '''# EXTENSION ASSOCIÉE (${input.selectedExtensionName ?? 'Outil interactif'})
${input.selectedExtensionPrompt}
Intègre dans les leçons des exemples préparant à utiliser cet outil.'''
              : '''# ASSOCIATED EXTENSION (${input.selectedExtensionName ?? 'Interactive tool'})
${input.selectedExtensionPrompt}
Include examples preparing learners to use this tool.''')
        : '';

    final calibration = _buildLevelAndClassCalibration(input, isFr);

    return isFr
        ? '''# INFORMATIONS DU COURS
- Nom : ${input.nom}
- Description : ${input.description}

# $calibration

# STRUCTURE DES CHAPITRES
$chapitresBlock
${docsBlock.isNotEmpty ? '\n$docsBlock\n' : ''}${extensionBlock.isNotEmpty ? '\n$extensionBlock\n' : ''}'''
        : '''# COURSE INFO
- Name: ${input.nom}
- Description: ${input.description}

# $calibration

# CHAPTER STRUCTURE
$chapitresBlock
${docsBlock.isNotEmpty ? '\n$docsBlock\n' : ''}${extensionBlock.isNotEmpty ? '\n$extensionBlock\n' : ''}''';
  }

  static String _commonSchemaBlock(
    CourseWizardInput input,
    bool isFr, {
    required String leconHint,
    required String explicationDetailleeHint,
    required String exoHint,
  }) {
    final langCode = LocaleProvider.normalizeCode(input.langue);
    final extField = input.selectedExtensionId != null
        ? ',\n    "requiredExtension": "${input.selectedExtensionId}"'
        : '';
    return '''# ${isFr ? 'SCHÉMA JSON OBLIGATOIRE' : 'REQUIRED JSON SCHEMA'} (schemaVersion "1.0")
{
  "schemaVersion": "1.0",
  "meta": {
    "objectif": "${input.objectif}",
    "langue": "$langCode",
    "hasTerminal": ${input.enableTerminal},
    "hadDocuments": ${input.hasDocuments}$extField
  },
  "matiere": {
    "id": "${input.matiereId}",
    "nom": "${_escape(input.nom)}",
    "description": "${_escape(input.description)}",
    "icone": "book",
    "couleur": "#3498DB",
    "durationMinutes": ${input.durationMinutes ?? 120}
  },
  "notions": [
    {
      "id": "n1",
      "titre": "${isFr ? 'Titre du chapitre' : 'Chapter title'}",
      "niveau": "debutant",
      "description": "${isFr ? 'Résumé court' : 'Short summary'}",
      "section": "${isFr ? 'Optionnel' : 'Optional'}",
      "contexte": "informatique|code|droit|math|science|histoire|langue|economie|art|sante|geographie|philosophie|physique|chimie|biologie"
    }
  ],
  "lecons": [
    {
      "id": "l1",
      "notionId": "n1",
      "titre": "${isFr ? 'Titre leçon' : 'Lesson title'}",
      "contenu": "$leconHint",
      "explicationDetaillee": "$explicationDetailleeHint"
    }
  ],
  "exercices": [
    {
      "id": "e1",
      "notionId": "n1",
      "type": "qcm",
      "question": "$exoHint",
      "options": ["A", "B", "C", "D"],
      "bonneReponseIndex": 0,
      "explication": "${isFr ? 'Justification claire et concise' : 'Clear, concise justification'}"
    }
  ]
}

# ${isFr ? 'ICÔNES matiere.icone' : 'ICONS matiere.icone'}
"code" | "computer" | "science" | "history" | "language" | "math" | "law" | "eco" | "food" | "sewing" | "sport" | "finance" | "art" | "geography" | "philosophy" | "book"

# ${isFr ? 'CONTEXTES notion.contexte' : 'CONTEXTS notion.contexte'}
"informatique" | "code" | "droit" | "math" | "science" | "histoire" | "langue" | "economie" | "art" | "sante" | "geographie" | "philosophie" | "physique" | "chimie" | "biologie"

# ${isFr ? 'NIVEAUX notion.niveau' : 'LEVELS notion.niveau'}
"debutant" | "intermediaire" | "avance"''';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PROMPT 1 : RÉVISION EXPRESS — FRAPPE CHIRURGICALE & FLASHCARDS
  // ═══════════════════════════════════════════════════════════════════════════

  static String _buildRevisionPrompt(CourseWizardInput input) {
    final langOpt = LocaleProvider.optionFor(input.langue);
    final isFr = langOpt.code == 'fr';
    final rules = _commonHeaderRules(input, isFr);
    final shared = _commonSharedBlocks(input, isFr);

    if (isFr) {
      final schema = _commonSchemaBlock(
        input,
        true,
        leconHint:
            '### Question flash : ...\\nRéponse directe en 2-3 lignes max.\\n\\n### Formule / Règle clé : ...\\nÉnoncé exact + condition d’application.\\n\\n### Piège d’examen : ...\\nErreur classique à éviter + réflexe.',
        explicationDetailleeHint:
            'Fiche mémo express pour révision rapide (PDF) : synthèse télégraphique en 4 points maximum + piège principal + astuce mnémotechnique.',
        exoHint: 'Question type contrôle/examen qui force à réfléchir ou débusquer un piège ?',
      );
      return '''# RÔLE — PROMPT « RÉVISION EXPRESS / FRAPPE CHIRURGICALE »
Tu es un coach d’examen redoutable d’efficacité. L’élève veut RÉVISER VITE ET BIEN ce qui tombe réellement aux interrogations et examens.
ÉNERGIE : **FRAPPE CHIRURGICALE**. Zéro verbiage. Zéro introduction de politesse. Zéro bla-bla. Chaque phrase doit rapporter des points.

$rules

$shared

# EXIGENCES PÉDAGOGIQUES SPÉCIFIQUES (MODE FLASHCARDS)
1. **Conçu pour l’affichage en Flashcards (Recto = titre `###`, Verso = contenu)** :
   - CHAQUE section `###` dans `lecons[].contenu` devient une flashcard recto/verso !
   - Le titre `###` doit être un **déclencheur de mémoire actif** (ex: `### Définition express : ...`, `### Formule clé : ...`, `### Question réflexe : ...`, `### Piège classique : ...`, `### À savoir par cœur : ...`).
   - Le corps sous chaque `###` doit être **ultra-concis (2 à 4 lignes max)** : la réponse brute, les mots-clés exacts en **gras**, et une micro-astuce.
   - Utilise `> ? Indice / Piège` uniquement pour les alertes d’examen vraiment utiles.
   - Génère **3 à 5 sections `###` par leçon** (donc 3 à 5 vraies flashcards chirurgicales).
2. **Focus 100 % sur ce qui tombe le plus souvent** :
   - Privilégie les règles incontournables, formules, définitions exactes, comparaisons rapides et pièges récurrents.
   - Coupe impitoyablement tout détail secondaire ou développement littéraire.
3. **Exercices QCM intenses (Rappel actif)** :
   - Génère **OBLIGATOIREMENT 3 à 4 QCM par notion** (toutes les notions sans exception !).
   - Varie les angles : question directe, contre-exemple, « quelle affirmation est fausse ? », petit calcul/cas concret rapide, piège de formulation.
   - Explications ultra-nettes (1 à 2 phrases percutantes : pourquoi c’est vrai + pourquoi l’erreur classique est fausse).
4. **Exemples de code (si pertinent)** : courts et commentés ligne par ligne (`// ...`).

$schema

Génère maintenant le JSON complet de ce kit de révision chirurgical.''';
    }

    final schema = _commonSchemaBlock(
      input,
      false,
      leconHint:
          '### Flash question: ...\\nDirect answer in 2-3 crisp lines max.\\n\\n### Key formula / rule: ...\\nExact rule + when to apply it.\\n\\n### Exam trap: ...\\nClassic mistake to avoid + quick reflex.',
      explicationDetailleeHint:
          'Express cheat sheet for PDF review: 4 ultra-concise bullet points + main trap + memory hook.',
      exoHint: 'High-frequency exam question forcing active recall or catching a trap?',
    );
    return '''# ROLE — "SURGICAL REVISION" PROMPT
You are a ruthless, high-efficiency exam coach. The learner wants FAST, LASER-FOCUSED revision of what actually appears on tests and exams.
ENERGY: **SURGICAL STRIKE**. Zero fluff. Zero long intros. Zero filler. Every single word must earn exam points.

$rules

$shared

# SPECIFIC PEDAGOGICAL REQUIREMENTS (FLASHCARD MODE)
1. **Built for Flip Flashcards (Front = `###` heading, Back = body)**:
   - Every `###` section inside `lecons[].contenu` is rendered as a flip flashcard!
   - The `###` heading MUST be an **active recall trigger** (e.g. `### Express definition: ...`, `### Key formula: ...`, `### Reflex question: ...`, `### Classic trap: ...`, `### Must memorize: ...`).
   - The body under each `###` MUST be **ultra-concise (2 to 4 lines max)**: direct answer, key words in **bold**, and one micro-cue.
   - Include **3 to 5 `###` sections per lesson**.
2. **100% Exam-Yield Focus**: prioritize core rules, formulas, exact definitions, fast comparisons, and classic traps. Cut all fluff.
3. **High-Intensity Recall QCMs**:
   - Generate **3 to 4 QCMs per notion** (EVERY notion, no exceptions!).
   - Mix direct recall, "which is FALSE?", mini-problems, and trap distractors.
   - Explanations must be sharp (1–2 punchy sentences).
4. **Code examples (if applicable)**: short, every line commented (`// ...`).

$schema

Generate the complete surgical revision JSON now. ALL content MUST be in ${langOpt.englishName} (${langOpt.nativeName}).''';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PROMPT 2 : COMPRÉHENSION DE A À Z — COMPLET & GUIDÉ
  // ═══════════════════════════════════════════════════════════════════════════

  static String _buildComprehensionPrompt(CourseWizardInput input) {
    final langOpt = LocaleProvider.optionFor(input.langue);
    final isFr = langOpt.code == 'fr';
    final rules = _commonHeaderRules(input, isFr);
    final shared = _commonSharedBlocks(input, isFr);

    if (isFr) {
      final schema = _commonSchemaBlock(
        input,
        true,
        leconHint:
            '### Définition\\nTexte clair et progressif.\\n\\n### Exemple\\nIllustration concrète.',
        explicationDetailleeHint:
            'OBLIGATOIRE — Analogie concrète de la vie quotidienne (3-5 phrases), décryptage ligne par ligne si code, pièges courants et conseil de mémorisation (6-10 phrases au total).',
        exoHint: 'Question progressive vérifiant la compréhension réelle ?',
      );
      return '''# RÔLE — PROMPT « COMPRÉHENSION DE A À Z »
Tu es un auteur pédagogique expert. Tu construis un cours complet, progressif et limpide pour que l’apprenant maîtrise le sujet **de A à Z** sans aucune zone d’ombre.
ÉNERGIE : **GUIDE COMPLET, STRUCTURÉ & RASSURANT**. On part du socle et on monte marche par marche.

$rules

$shared

# EXIGENCES PÉDAGOGIQUES SPÉCIFIQUES (A À Z)
1. **Au moins 2 leçons et au moins 2 exercices QCM par notion** (toutes les notions sans exception).
2. **Format interactif des leçons (`lecons[].contenu`)** :
   - 2 à 4 sections `###` minimum par leçon (`### Concept`, `### Exemple`, `### Attention`, `### À retenir`, `### Syntaxe / Code`).
   - 5 à 8 lignes d’explication limpide par section `###`, phrase par phrase, sans sauter d’étape logique.
   - Utilise `> ? Titre court` puis lignes `> ...` pour les encarts d’approfondissement (tap pour révéler).
   - **Code commenté obligatoire** : si un exemple contient du code/pseudo-code, CHAQUE ligne doit être commentée (`// explication`).
3. **Explication détaillée PDF (`lecons[].explicationDetaillee`)** :
   - OBLIGATOIRE pour chaque leçon (6 à 10 phrases) : analogie du quotidien + décryptage pas à pas des exemples + pièges fréquents + conseil de mémorisation.
4. **Exercices gradués** : vérifient d’abord la compréhension fondamentale puis l’application pratique.

$schema

Génère maintenant le JSON complet du cours A à Z.''';
    }

    final schema = _commonSchemaBlock(
      input,
      false,
      leconHint:
          '### Definition\\nClear, progressive explanation.\\n\\n### Example\\nConcrete illustration.',
      explicationDetailleeHint:
          'MANDATORY — Everyday analogy (3-5 sentences), step-by-step breakdown of examples/code, common pitfalls, and memorization tip (6-10 sentences total).',
      exoHint: 'Progressive question checking real understanding?',
    );
    return '''# ROLE — "A-TO-Z UNDERSTANDING" PROMPT
You are an expert educational author crafting a complete, crystal-clear, step-by-step course so the learner masters the topic **from A to Z** with zero blind spots.
ENERGY: **COMPLETE, STRUCTURED & GUIDED**. Build from fundamentals upward one step at a time.

$rules

$shared

# SPECIFIC PEDAGOGICAL REQUIREMENTS (A TO Z)
1. **At least 2 lessons and at least 2 QCM exercises per notion** (ALL notions without exception).
2. **Interactive lesson format (`lecons[].contenu`)**:
   - 2 to 4 `###` sections per lesson (`### Concept`, `### Example`, `### Warning`, `### Key Points`, `### Syntax / Code`).
   - 5 to 8 clear lines per `###` section, skipping no logical step.
   - Use `> ? Short title` followed by `> ...` lines for tap-to-reveal deep dives.
   - **Commented code mandatory**: if code/pseudocode appears, comment EVERY line (`// explanation`).
3. **Detailed PDF explanation (`lecons[].explicationDetaillee`)**:
   - MANDATORY for every lesson (6–10 sentences): everyday analogy + step-by-step breakdown + common pitfalls + memorization tip.
4. **Graded exercises**: check core comprehension first, then practical application.

$schema

Generate the complete A-to-Z course JSON now. ALL content MUST be in ${langOpt.englishName} (${langOpt.nativeName}).''';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PROMPT 3 : CULTURE & CURIOSITÉ — IMMERSION & NATUREL
  // ═══════════════════════════════════════════════════════════════════════════

  static String _buildCulturePrompt(CourseWizardInput input) {
    final langOpt = LocaleProvider.optionFor(input.langue);
    final isFr = langOpt.code == 'fr';
    final rules = _commonHeaderRules(input, isFr);
    final shared = _commonSharedBlocks(input, isFr);

    if (isFr) {
      final schema = _commonSchemaBlock(
        input,
        true,
        leconHint:
            '### L’histoire derrière...\\nUn récit captivant et naturel qui donne envie de lire la suite.\\n\\n### Dans la vraie vie\\nComment ce concept se cache autour de nous au quotidien.',
        explicationDetailleeHint:
            'Récit d’ouverture et prolongement culturel : origine surprenante, lien avec un autre domaine (science, histoire, art, quotidien) et anecdote mémorable (5-8 phrases).',
        exoHint: 'Question ludique ou intrigante inspirée d’une anecdote du cours ?',
      );
      return '''# RÔLE — PROMPT « CULTURE & CURIOSITÉ / IMMERSION NATURELLE »
Tu es un conteur passionné et un grand vulgarisateur (dans l’esprit d’un excellent documentaire ou d’une discussion captivante).
ÉNERGIE : **IMMERSION, NATUREL & ÉMERVEILLEMENT**. Zéro ton scolaire rigide. Zéro liste froide à apprendre par cœur. L’apprenant doit sourire, être surpris et retenir naturellement parce que c’est passionnant.

$rules

$shared

# EXIGENCES PÉDAGOGIQUES SPÉCIFIQUES (IMMERSION & NATUREL)
1. **Voix vivante et storytelling naturel** :
   - Ouvre chaque leçon par une situation concrète, une énigme, un détail historique ou une observation du quotidien.
   - Écris comme si tu expliquais un sujet fascinant à un ami curieux (en adaptant strictement le vocabulaire à la classe cible !).
2. **Structure éditoriale magazine (`lecons[].contenu`)** :
   - 3 à 4 sections `###` immersives par leçon (ex: `### L’histoire derrière...`, `### Dans la vraie vie`, `### Comment ça marche vraiment`, `### Le saviez-vous ?`, `### Liens inattendus`).
   - Insère des encarts `> ? Anecdote` ou `> ? Le saviez-vous ?` (tap pour révéler) avec des faits surprenants et véridiques.
   - Fais des **ponts interdisciplinaires** (histoire, nature, technologie, vie quotidienne, art, société).
3. **Exercices de curiosité (2 à 3 QCM par notion)** :
   - Des questions ludiques, intrigantes ou de « vrai du faux culturel » — jamais des pièges scolaires secs.
   - Les explications prolongent le plaisir de découvrir avec un fait bonus mémorable.
4. **Explication détaillée PDF (`lecons[].explicationDetaillee`)** :
   - Un complément de lecture fluide (anecdote bonus + connexion avec d’autres savoirs + piste pour explorer plus loin).

$schema

Génère maintenant le JSON complet de ce parcours immersif Culture & Curiosité.''';
    }

    final schema = _commonSchemaBlock(
      input,
      false,
      leconHint:
          '### The story behind it\\nAn engaging, natural narrative that sparks curiosity.\\n\\n### In real life\\nWhere this idea hides in our everyday world.',
      explicationDetailleeHint:
          'Cultural deepening: surprising origin, unexpected cross-disciplinary link, and memorable real-world story (5-8 sentences).',
      exoHint: 'Fun, intriguing curiosity question inspired by the story?',
    );
    return '''# ROLE — "CULTURE & CURIOSITY / NATURAL IMMERSION" PROMPT
You are a captivating storyteller and master science/culture communicator (like a great documentary host chatting with a curious listener).
ENERGY: **IMMERSION, NATURAL FLOW & WONDER**. Zero dry textbook stiffness. Zero rote memorization walls. Make the learner smile, gasp, and remember naturally because it is genuinely fascinating.

$rules

$shared

# SPECIFIC PEDAGOGICAL REQUIREMENTS (IMMERSION & NATURAL)
1. **Living, natural storytelling voice**:
   - Hook every lesson with a real-life moment, a mystery, a surprising origin, or an everyday observation.
   - Write warmly and naturally as if talking to a curious friend (while strictly matching the target grade’s vocabulary!).
2. **Editorial magazine structure (`lecons[].contenu`)**:
   - 3 to 4 immersive `###` sections per lesson (e.g. `### The story behind it`, `### In real life`, `### How it really works`, `### Did you know?`, `### Unexpected connections`).
   - Add `> ? Anecdote` or `> ? Did you know?` tap-to-reveal boxes with genuine surprising facts.
   - Weave **cross-disciplinary bridges** (history, nature, tech, everyday life, art, society).
3. **Curiosity QCMs (2 to 3 per notion)**:
   - Playful, surprising, thought-provoking questions — never dry rote exam traps.
   - Explanations reward curiosity with an extra memorable fact.
4. **PDF deep-dive (`lecons[].explicationDetaillee`)**:
   - Smooth bonus reading (extra anecdote + big-picture connection + where to explore next).

$schema

Generate the complete immersive Culture & Curiosity JSON now. ALL content MUST be in ${langOpt.englishName} (${langOpt.nativeName}).''';
  }

  static String _escape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n');
}
