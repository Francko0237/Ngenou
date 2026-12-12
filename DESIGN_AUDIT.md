# Audit du Système de Design — Ngenou

Cet audit recense l'ensemble des écrans, feuilles et dialogues de `lib/features/`, mesure les valeurs codées en dur (`Color(0x...)` / `Colors.xxx`, `TextStyle(...)`, `BorderRadius` / `EdgeInsets`), identifie les composants dupliqués à remplacer, analyse les écarts de `parametres_page.dart` et propose un ordre de migration priorisé.

---

## 1. Inventaire complet des pages, feuilles et dialogues

### Accueil & Navigation
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Accueil (Shell mobile/desktop) | `lib/features/accueil/accueil_page.dart` | 8 | 2 | 16 | Déjà migré (Phase 1) |
| Onglet Découvrir | `lib/features/accueil/tabs/decouvrir_tab.dart` | 9 | 10 | 13 | Déjà migré (Phase 1) |
| Onglet Communauté | `lib/features/accueil/tabs/communaute_tab.dart` | 4 | 2 | 2 | Faible |
| Onglet Cours | `lib/features/accueil/tabs/cours_tab.dart` | 0 | 0 | 0 | Déjà migré (Lot 4) |
| Onglet Explorer | `lib/features/accueil/tabs/explorer_tab.dart` | 27 | 6 | 8 | Moyen |
| Onglet Quotidien | `lib/features/accueil/tabs/quotidien_tab.dart` | 0 | 0 | 0 | Déjà migré (Lot 4) |
| Tuteur IA global | `lib/features/accueil/ai_global_chat_page.dart` | 202 | 41 | 71 | Élevé |

### Social & Messagerie
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Carte de publication | `lib/features/social/widgets/social_post_card.dart` | 9 | 9 | 7 | Déjà migré (Phase 1) |
| Feuille commentaires | `lib/features/social/post_comments_sheet.dart` | 17 | 13 | 21 | Faible (aligné) |
| Compositeur de publication | `lib/features/social/post_composer_page.dart` | 6 | 6 | 7 | Faible |
| Détail d'une publication | `lib/features/social/post_detail_page.dart` | 2 | 1 | 1 | Faible |
| Éditeur d'image | `lib/features/social/image_editor_page.dart` | 30 | 5 | 12 | Moyen (palette dessin attendue) |
| Notifications | `lib/features/social/notifications_page.dart` | 20 | 8 | 14 | Faible |
| Amis & Messages | `lib/features/social/friends_page.dart` | 17 | 13 | 13 | Faible |
| Tchat direct (1-à-1) | `lib/features/social/direct_chat_page.dart` | 12 | 6 | 7 | Faible |
| Groupes (liste & découverte) | `lib/features/social/groups_page.dart` | 5 | 4 | 5 | Faible |
| Détail d'un groupe | `lib/features/social/group_detail_page.dart` | 6 | 14 | 11 | Moyen |
| Formulaire groupe (dialogue) | `lib/features/social/widgets/group_form_dialog.dart` | 2 | 1 | 7 | Faible |
| Profil public | `lib/features/social/public_profile_page.dart` | 18 | 9 | 6 | Faible |
| Espace personnel | `lib/features/social/personal_space_page.dart` | 2 | 2 | 4 | Faible |
| Lecteur PDF intégré | `lib/features/social/widgets/in_app_pdf_viewer_page.dart` | 1 | 1 | 1 | Faible |
| Widgets tchat riche | `lib/features/social/widgets/rich_chat_widgets.dart` | 58 | 23 | 41 | Moyen |
| Carte article média | `lib/features/social/widgets/media_article_card.dart` | 10 | 7 | 9 | Faible |

### Authentification, Onboarding & Paramètres
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Connexion / Inscription | `lib/features/auth/login_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Splash Screen | `lib/features/splash/splash_screen.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Onboarding | `lib/features/splash/onboarding_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Configuration marque | `lib/features/splash/brand_setup_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Overlay synchro initiale | `lib/features/splash/initial_sync_overlay.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Paramètres du compte | `lib/features/parametres/parametres_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Modifier le profil | `lib/features/parametres/edit_profile_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |
| Politique de confidentialité | `lib/features/parametres/privacy_policy_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 3) |

### Cours, Catalogue, Exercices & Création de cours
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Liste des cours d'une matière | `lib/features/cours/cours_list_page.dart` | 32 | 9 | 17 | Moyen |
| Page Leçon | `lib/features/cours/lecon_page.dart` | 72 | 20 | 34 | Élevé |
| Feuille Tuteur IA (cours) | `lib/features/cours/widgets/ai_tutor_chat_sheet.dart` | 109 | 18 | 46 | Élevé |
| Catalogue public | `lib/features/catalogue/catalogue_courses_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 4) |
| Exercices | `lib/features/exercice/exercice_page.dart` | 9 | 1 | 2 | Faible |
| Résultat d'exercice | `lib/features/exercice/resultat_page.dart` | 5 | 4 | 3 | Faible |
| Studio de création de cours | `lib/features/course_builder/course_studio_page.dart` | 59 | 23 | 49 | Moyen |
| Assistant création cours | `lib/features/course_builder/course_builder_wizard_page.dart` | 231 | 66 | 93 | Élevé |
| Import de cours | `lib/features/course_builder/course_import_page.dart` | 6 | 5 | 2 | Faible |
| Gestion cours personnalisé | `lib/features/course_builder/manage_custom_course_page.dart` | 3 | 2 | 1 | Faible |
| Tableau de bord enseignant | `lib/features/enseignant/enseignant_dashboard_page.dart` | 45 | 18 | 28 | Moyen |

### Quotidien : Défis, Tâches, Planning, Progression
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Défis quotidiens | `lib/features/defis/daily_defis_page.dart` | 117 | 27 | 45 | Élevé |
| Résolution défi algo | `lib/features/defis/daily_defi_algo_solve_page.dart` | 38 | 8 | 17 | Moyen |
| Liste des défis | `lib/features/defis/defis_list_page.dart` | 9 | 3 | 6 | Faible |
| Résolution défi | `lib/features/defis/defi_solve_page.dart` | 11 | 5 | 8 | Faible |
| Hub des tâches | `lib/features/tasks/tasks_hub_page.dart` | 0 | 0 | 0 | Déjà migré (Lot 4) |
| Feuille ajout tâche | `lib/features/tasks/widgets/add_task_sheet.dart` | 0 | 0 | 0 | Déjà migré (Lot 4) |
| Feuille action tâche | `lib/features/tasks/widgets/task_action_sheet.dart` | 6 | 2 | 8 | Faible |
| Planning | `lib/features/planning/planning_page.dart` | 50 | 17 | 24 | Moyen |
| Détail planning | `lib/features/planning/schedule_detail_page.dart` | 116 | 40 | 47 | Élevé |
| Assistant planning | `lib/features/planning/schedule_wizard_page.dart` | 145 | 40 | 61 | Élevé |
| Dialogue alarme tâche | `lib/features/planning/widgets/task_alarm_dialog.dart` | 9 | 4 | 6 | Faible |
| Progression | `lib/features/progression/progression_page.dart` | 138 | 43 | 59 | Élevé |

### Projets, Terminal, Outils Maths, Extensions & Admin
| Écran / Composant | Fichier | Couleurs en dur | TextStyle en dur | Rayons/Espacements en dur | Difficulté |
|---|---|---:|---:|---:|---|
| Détail projet | `lib/features/projets/projet_detail_page.dart` | 50 | 15 | 16 | Moyen |
| Assistant création projet | `lib/features/projets/create_project_wizard_page.dart` | 56 | 20 | 20 | Moyen |
| Terminal algo | `lib/features/terminal/terminal_page.dart` | 85 | 27 | 51 | Élevé |
| Fichiers algo | `lib/features/terminal/fichiers_page.dart` | 87 | 30 | 57 | Élevé |
| Outils maths (3 pages) | `lib/features/math_tools/*.dart` | 187 | 58 | 88 | Moyen-Élevé |
| Gestionnaire d'extensions | `lib/features/extensions/extensions_manager_page.dart` | 103 | 32 | 45 | Élevé |
| Hôte & Runtime extension | `lib/features/extensions/extension_host_page.dart`, `universal_dynamic_extension_runtime.dart` | 94 | 33 | 41 | Élevé |
| Admin Validation enseignants | `lib/features/admin/teacher_requests_admin_page.dart` | 6 | 2 | 3 | Faible |
| Admin Sources médias | `lib/features/admin/media_sources_admin_page.dart` | 0 | 1 | 1 | Faible |
| Admin Avis & Satisfaction | `lib/features/admin/app_feedback_admin_page.dart` | 11 | 8 | 11 | Faible |

---

## 2. Composants dupliqués à remplacer par les widgets partagés

1. **Cartes personnalisées (`Container` avec `BoxDecoration` + bordure + rayon)** :
   - Présents dans `ngenou_ui.dart` (`NgenouCard`), `parametres_page.dart` (`_card`), `public_profile_page.dart` (`_buildSectionCard`), `cours_tab.dart`, `quotidien_tab.dart`, `progression_page.dart`, `catalogue_courses_page.dart`.
   - **Remplacement** : `AppCard` (`lib/core/widgets/app_card.dart`).
2. **Avatars avec repli initiale (`CircleAvatar` dupliqué)** :
   - Présents dans `friends_page.dart`, `direct_chat_page.dart`, `public_profile_page.dart`, `group_detail_page.dart`, `groups_page.dart`, `teacher_requests_admin_page.dart`.
   - **Remplacement** : `UserAvatar` (`lib/core/widgets/user_avatar.dart`).
3. **Feuilles modales (`showModalBottomSheet` avec poignée manuelle et coins en dur)** :
   - Présents dans `tasks/widgets/add_task_sheet.dart`, `tasks/widgets/task_action_sheet.dart`, `parametres_page.dart` (`_openAppFeedbackSheet`), `cours/widgets/ai_tutor_chat_sheet.dart`.
   - **Remplacement** : `showAppModalBottomSheet` + `AppBottomSheet` (`lib/core/widgets/app_bottom_sheet.dart`).
4. **Onglets pilules (`NgenouPillTabs`)** :
   - Présents dans `communaute_tab.dart`, `friends_page.dart`, `groups_page.dart`, `notifications_page.dart`, `app_feedback_admin_page.dart`.
   - **Remplacement** : `AppTabBar` (`lib/core/widgets/app_tab_bar.dart`).
5. **États vides (`NgenouEmptyState`)** :
   - Présents dans `friends_page.dart`, `groups_page.dart`, `notifications_page.dart`, `app_feedback_admin_page.dart`.
   - **Remplacement** : `AppEmptyState` (`lib/core/widgets/app_empty_state.dart`).
6. **Champs texte (`ngenouInputDecoration`)** :
   - Présents dans `friends_page.dart`, `groups_page.dart`, `post_composer_page.dart`, `rich_chat_widgets.dart`.
   - **Remplacement** : `AppTextField` (`lib/core/widgets/app_text_field.dart`).

---

## 3. Lot 3 — Paramètres & Profil : corrections apportées ✅

`parametres_page.dart` et `edit_profile_page.dart` sont désormais entièrement alignés sur le système :

- **0 couleur codée en dur** : surfaces (`background`, `cardSurface`, `subtleSurface`), textes (`textPrimary`, `textSecondary`), bordures (`border`, `divider`) et couleurs sémantiques (`primary`, `success`, `error`, `warning`, `info`) viennent de `context.colors`.
- **0 `TextStyle` codé en dur** : titres, sous-titres, corps et libellés utilisent `context.text`.
- **Cartes** : l'ancien `_card` local (rayon 16 px + ombres manuelles) est remplacé par `AppCard` (rayon `AppRadius.card` = 20 px, hover desktop, dégradé sombre).
- **Lignes d'option** : `_settingsTile` est remplacé par `AppSettingsTile` (composant partagé) ; les interrupteurs s'appuient sur `SwitchThemeData` du thème au lieu de couleurs locales.
- **Libellés de section** : `_sectionLabel` remplacé par `AppSectionLabel`.
- **Avatars** : `UserAvatar` gère l'image réseau, l'aperçu `imageBytes` et le repli initiale.
- **Formulaires** : `AppTextFormField` fournit les champs validables (nom, contact, bio, justificatif enseignant).
- **Feuilles & dialogues** : le sélecteur de sonnerie et la feuille d'avis utilisent `showAppModalBottomSheet` + `AppBottomSheet` (tiroir mobile / dialogue centré desktop). Les `AlertDialog` s'appuient sur le thème global.
- **Boutons** : `AppButton` (`primary`, `tonal`, `outlined`, `loading`, `color` sémantique) remplace les boutons stylés localement.
- **Desktop** : contenu centré sur `AppBreakpoints.feedMaxWidth` (720 px) via `context.isDesktop`, plus de `MediaQuery.sizeOf`.
- **Modernisation** : les options de sonnerie utilisent `RadioGroup` (RadioListTile `groupValue`/`onChanged` étant dépréciés).

---

## 3 bis. Lot 3 — Authentification & Onboarding : corrections apportées ✅

`login_page.dart`, `onboarding_page.dart` et `privacy_policy_page.dart` rejoignent le système :

- **Connexion / Inscription** : `AppCard` pour le bloc formulaire, `AppTextFormField` pour tous les champs (téléphone, e-mail, mot de passe, OTP), `AppButton` pour « Se connecter » (spinner intégré) et « J'ai compris », `AppChip` pour le niveau scolaire. Tous les libellés viennent de `context.text`, toutes les surfaces de `context.colors` (plus de `AppColors.*` ni de `Colors.white/black`).
- **Dialogues** : confirmation d'e-mail et réinitialisation en 3 étapes utilisent le thème (`cardSurface`, `subtleSurface`, erreurs en `error`), rayons `AppRadius.card`/`AppRadius.sm`.
- **Onboarding** : les dégradés de marque sont désormais centralisés dans `AppBrandPalette` (`app_brand_tokens.dart`) ; le contenu posé sur le dégradé utilise `AppBrandPalette.onGradient` / `onGradientMuted`. Toute la typographie passe par `context.text` (plus de `GoogleFonts.poppins` local). Contenu centré à `AppBreakpoints.feedMaxWidth` sur tablette/desktop.
- **Politique de confidentialité / CGU** : `AppCard` pour l'en-tête et les clauses, `AppBadge` pour le badge « conforme RGPD », tons sémantiques (`info`, `success`, `warning`, `error`, `primary`) pour les icônes, `TabBar` tokenisée, contenu centré à 720 px.
- **Responsive** : `context.isDesktop` / `context.screenWidth` remplacent les seuils `MediaQuery.sizeOf(...).width` locaux.
- **Splash & démarrage** : `splash_screen.dart` construit ses tokens/typographie via `AppColorTokens` + `AppTypography` (le widget vit au-dessus du `MaterialApp`) ; `brand_setup_page.dart` et `initial_sync_overlay.dart` passent sur `AppCard`, `AppButton` et `context.colors`/`context.text`.

---

## 3 ter. Lot 4 — Onglets principaux : corrections apportées ✅

`cours_tab.dart`, `quotidien_tab.dart`, `catalogue_courses_page.dart`, `tasks_hub_page.dart` et `add_task_sheet.dart` sont désormais alignés sur le système :

- **0 couleur / 0 `TextStyle` codés en dur** : surfaces (`background`, `cardSurface`, `subtleSurface`, `elevatedSurface`), textes (`textPrimary`, `textSecondary`, `textDisabled`), bordures (`border`, `divider`) et tons sémantiques (`primary`, `success`, `error`, `warning`, `info`) via `context.colors` / `context.text`.
- **Cartes** : stats, résumé « reprendre », tâches et planning utilisent `AppCard` (rayon 20, hover desktop, dégradé sombre) ; les cartes de cours du catalogue passent sur `AppCard` + `ClipRRect`.
- **États vides** : `AppEmptyState` remplace les blocs locaux (aucun projet, aucun cours, connexion impossible, aucune tâche, historique vide).
- **Boutons & chips** : `AppButton` (primaire, tonal, outlined, texte, `loading`, `color` sémantique) et `AppChip` remplacent les `FilledButton`/`OutlinedButton`/pilules stylés localement ; `AppBadge` pour la pastille « EN COURS ».
- **Champs** : recherche du catalogue et de l'historique via `AppTextField` ; le formulaire de tâche utilise `AppTextFormField`.
- **Feuilles** : le menu « Outils & Bilan » et l'ajout/édition de tâche passent sur `showAppModalBottomSheet` + `AppBottomSheet` (tiroir mobile, dialogue centré desktop, poignée et en-tête standardisés).
- **Dégradés** : le héros du défi quotidien s'appuie sur `info`/`primary` ; la carte « Nouveau projet » sur `AppBrandPalette.coursGradient` ; les voiles de couverture utilisent `AppBrandPalette.shadow`.
- **Responsive** : `AppBreakpoints.largeDesktop`/`feedMaxWidth` et `context.screenWidth` remplacent les seuils locaux ; plus de `MediaQuery.sizeOf(...).width >= X`.

---

## 4. Ordre de migration proposé (de la plus visible à la moins visible)

1. **Lot 1 — Cœur Social & Navigation** *(déjà très proche de Découvrir)* :
   - `communaute_tab.dart`, `notifications_page.dart`, `friends_page.dart`, `direct_chat_page.dart`, `public_profile_page.dart`, `post_composer_page.dart`, `post_detail_page.dart`.
2. **Lot 2 — Groupes & Tchat riche** :
   - `groups_page.dart`, `group_detail_page.dart`, `group_form_dialog.dart`, `rich_chat_widgets.dart`.
3. **Lot 3 — Paramètres & Authentification** :
   - ✅ `parametres_page.dart`, ✅ `edit_profile_page.dart`, ✅ `login_page.dart`, ✅ `onboarding_page.dart`, ✅ `privacy_policy_page.dart` — **terminés**
4. **Lot 4 — Onglets principaux Cours & Quotidien** :
   - ✅ `cours_tab.dart`, ✅ `quotidien_tab.dart`, ✅ `catalogue_courses_page.dart`, ✅ `tasks_hub_page.dart`, ✅ `add_task_sheet.dart` — **terminés**
5. **Lot 5 — Écrans d'apprentissage & Productivité** :
   - `cours_list_page.dart`, `lecon_page.dart`, `ai_global_chat_page.dart`, `ai_tutor_chat_sheet.dart`, `daily_defis_page.dart`, `progression_page.dart`, `planning_page.dart`.
6. **Lot 6 — Outils avancés, Création de cours & Admin** :
   - `course_studio_page.dart`, `course_builder_wizard_page.dart`, `terminal_page.dart`, `fichiers_page.dart`, `math_tools/*`, `extensions/*`, `admin/*`.
