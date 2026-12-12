# Ngenou - Project Info & Architecture

Ce document centralise toutes les informations essentielles sur le projet **Ngenou**, son architecture, ses fonctionnalités et l'historique des modifications. Il est conçu pour aider tout développeur (ou IA) à comprendre rapidement le fonctionnement de l'application.

---

## 🚀 Présentation du Projet
**Ngenou** est une application d'apprentissage interactive développée en **Flutter**. L'application propose des parcours pédagogiques structurés en "Matières" (ex: Algorithmique, Micro-ordinateur). L'utilisateur lit des leçons, fait des exercices (QCM, QRO, Éditeur de code) et peut suivre sa progression globale.

### Fonctionnalités Clés
- **Apprentissage Multi-Matières** : L'application charge dynamiquement les leçons et exercices depuis un registre unifié.
- **Interpréteur Algorithmique** : Un véritable interpréteur (Lexer, Parser, Interpreter) embarqué permettant d'écrire, d'analyser et d'exécuter du pseudo-code avec affichage dans une console virtuelle.
- **Suivi de Progression** : Sauvegarde locale SQLite de l'avancement de l'utilisateur par matière et notion (Scores, nombre d'exercices réussis).
- **Routage Dynamique** : Utilisation de `go_router` pour une navigation web-friendly et des liens profonds.
- **Personnalisation** : Support du thème Clair / Sombre.

---

## 📂 Architecture des Dossiers (`lib/`)
Le projet utilise une architecture orientée "Features" (Fonctionnalités) couplée à un découpage métier.

- **`core/`** : Contient les éléments transversaux à toute l'application.
  - `database/` : Gestion de SQLite (`DatabaseHelper`).
  - `models/` : Modèles de données (`Matiere`, `Notion`, `Lecon`, `Exercice`, `Score`, `Progression`).
  - `providers/` : Gestion d'état globale (`ThemeProvider`, `ProgressionProvider`).
  - `theme/` : Couleurs et styles de l'application.
- **`features/`** : Les pages et interfaces de l'application.
  - `accueil/` : Écran d'accueil listant les matières.
  - `cours/` : Liste des notions (`CoursListPage`) et lecteur de leçons (`LeconPage`).
  - `exercice/` : Moteur de rendu des exercices (`ExercicePage`) et page de résultats (`ResultatPage`).
  - `progression/`, `parametres/`, `terminal/`, `defis/` : Autres écrans principaux.
- **`algo_interpreter/`** : Le cœur de l'interpréteur d'algorithmes (Lexer, Parser, Interpreter, Debugger, SyntaxHighlighter).
- **`modules/`** : Contient les données statiques (cours, leçons, exercices) séparées par matière.
  - `algorithmique/` : Données et cours d'Algorithmique.
  - `micro_ordi/` : Données et cours sur les Micro-ordinateurs.
  - `modules_registry.dart` : Registre central qui expose toutes les matières à l'application.

---

## 🛠️ Modèles Principaux
- **Matiere** : Une discipline (ex: "Algorithmique").
- **Notion** : Un chapitre ou concept clé dans une matière.
- **Lecon** : Le contenu théorique divisé en sections.
- **Exercice** : L'évaluation (Types: `qcm`, `qro`, `editeur`). Le modèle unifié accepte désormais les paramètres `options` et `bonneReponseIndex` pour les QCM modernes, tout en restant rétrocompatible avec `choixQcm` et `reponseAttendue`.

---

## 📝 Historique des Modifications (Changelog)

Veuillez ajouter ci-dessous chaque modification architecturale ou ajout de fonctionnalité important.

### [12 Déc 2026] - Design System : Lot 4 terminé (Onglets principaux)
- **Onglet Cours** : `cours_tab.dart` migré — stats et résumé « reprendre » sur `AppCard`, `AppBadge`/`AppButton`, menu Outils via `showAppModalBottomSheet` + `AppBottomSheet`, état vide de projets sur `AppEmptyState`, dégradé « Nouveau projet » via `AppBrandPalette`.
- **Onglet Quotidien** : `quotidien_tab.dart` migré — héros du défi tokenisé (`info`/`primary`), cartes tâches/planning sur `AppCard`, en-têtes et boutons via `context.text`/`AppButton`.
- **Catalogue public** : `catalogue_courses_page.dart` migré — recherche `AppTextField`, filtres `AppChip`, cartes `AppCard`, boutons `AppButton`, états chargement/erreur/vide via `AppEmptyState`, voiles et badges sur tokens.
- **Hub des tâches** : `tasks_hub_page.dart` migré — recherche `AppTextField`, filtres tokenisés, états vides `AppEmptyState`, navigation et FAB alignés sur `context.colors`.
- **Feuille de tâche** : `add_task_sheet.dart` migré — `showAppModalBottomSheet` + `AppBottomSheet`, `AppTextFormField`, `AppButton` (loading), sections durée/priorité/matière tokenisées.
- **Responsive** : `AppBreakpoints` et `context.screenWidth` remplacent les seuils `MediaQuery.sizeOf` locaux.
- **Tooling** : `flutter analyze lib` → 0 erreur (3 warnings préexistants hors périmètre), `flutter test` → 36/36.

### [12 Déc 2026] - Design System : Lot 3 terminé (Authentification & Onboarding)
- **Connexion / Inscription** : `login_page.dart` migré sur `context.colors` / `context.text` / `AppSpacing` / `AppRadius` — `AppCard`, `AppTextFormField` (téléphone, e-mail, mot de passe, OTP), `AppButton` (spinner intégré), `AppChip` (niveau scolaire). Dialogues de confirmation e-mail et de réinitialisation tokenisés.
- **Onboarding** : `onboarding_page.dart` migré ; les dégradés de marque sont centralisés dans `AppBrandPalette` (`lib/core/design/app_brand_tokens.dart`), typographie via `context.text`, contenu centré à 720 px sur desktop.
- **Politique de confidentialité / CGU** : `privacy_policy_page.dart` migré (`AppCard`, `AppBadge`, tons sémantiques, `TabBar` tokenisée, contenu centré 720 px).
- **Démarrage** : `splash_screen.dart`, `brand_setup_page.dart` et `initial_sync_overlay.dart` migrés (tokens + typographie du design system, `AppCard`, `AppButton`).
- **Composants** : `AppTextFormField` accepte `inputFormatters`, `textAlign`, `style` et `showCounter` ; `appInputDecoration` expose `counterText`.
- **Tooling** : `flutter analyze lib` → 0 erreur (3 warnings préexistants hors périmètre), tests unitaires inchangés.

### [12 Déc 2026] - Design System : Lot 3 (Paramètres & Profil)
- **Migration** : `parametres_page.dart` et `edit_profile_page.dart` passent intégralement sur les tokens (`context.colors`, `context.text`, `AppSpacing`, `AppRadius`) — plus aucune couleur ni `TextStyle` codés en dur.
- **Composants partagés ajoutés** : `AppSettingsTile` (ligne de paramètre), `AppSectionLabel` (intitulé de section), `AppTextFormField` (champ validable), variante `AppButtonVariant.outlined` et option `color` sur `AppButton`.
- **Composants enrichis** : `UserAvatar` accepte désormais des `imageBytes` pour l'aperçu local d'un avatar.
- **Modales** : sélecteur de sonnerie et feuille d'avis basculés sur `showAppModalBottomSheet` + `AppBottomSheet` (tiroir mobile / dialogue centré desktop) ; options de sonnerie modernisées avec `RadioGroup`.
- **Responsive/Desktop** : contenu centré sur `AppBreakpoints.feedMaxWidth` (720 px) et suppression des `MediaQuery.sizeOf` locaux.

### [03 Mai 2026] - Refonte Multi-Matières & Ajout de "Micro-ordinateur"
- **Architecture** : Création de `ModulesRegistry` pour centraliser les matières. L'application ne dépend plus uniquement de l'algorithmique.
- **Routage** : Modification de `go_router` pour accepter des paramètres dynamiques `/cours/:matiereId`. Correction d'un bug de navigation (stack réinitialisé par `context.go`) en utilisant `context.pop()` depuis les pages de résultats.
- **Progression** : Mise à jour de `ProgressionProvider` et `DatabaseHelper` pour sauvegarder et charger les données en filtrant par `matiereId`.
- **Modèles** : Mise à jour du modèle `Exercice` pour unifier les QCM avec les variables `options` et `bonneReponseIndex`.
- **Contenu** : Intégration complète de la matière "Micro-ordinateur" avec toutes ses leçons et exercices.
- **UI** : Le bouton flottant "Terminal" a été rendu exclusif à la matière "Algorithmique". Correction de l'outil `AlgoSyntaxController` pour le rendu syntaxique de base.

### [Avant Mai 2026] - Fondation du Projet
- Création de l'application Ngenou.
- Implémentation du moteur d'exécution Algo.
- Interface des cours, des leçons et des exercices d'algorithmique.
- Thème sombre et clair.
