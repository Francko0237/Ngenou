# Ngenou 2.0.0 — Résumé complet de session & Passation vers Linux

> Généré le 2026-12-28 pour continuer proprement sur **Linux** après la réinitialisation du PC Windows infecté.
> **Aucun mot de passe, token ou clé privée n'est inclus dans ce fichier.**

---

## 1. État global des projets

| Projet | Dépôt GitHub | Version | Backend Supabase |
|---|---|---|---|
| **Ngenou** (Android, Windows, Linux) | `Francko0237/Ngenou` | **`2.0.0+13`** | `https://qfthojymggrpdxfhhzii.supabase.co` |
| **Ngenou_Web** (Site vitrine & Admin) | `Francko0237/Ngenou_Web` | Site public `https://www.ngenou.top` | `https://qfthojymggrpdxfhhzii.supabase.co` |

*(L'ancienne URL `boarzpbrrztqjfnuckxq.supabase.co` ne doit plus exister nulle part — vérifié 0 occurrence dans `Ngenou/lib/` et `Ngenou/supabase/`.)*

---

## 2. Tout ce qui a été réalisé dans `Ngenou` (App)

### A. Cycle de vie, Onboarding & Auth
- Séparation propre première connexion vs retour (`lib/core/services/app_flow_service.dart`).
- `DatabaseHelper.hasAnySyncedUserActivity()` exclut `StudyTask.manualScheduleId`.
- `InitialSyncOverlay` affiché immédiatement à la reconnexion (prefetch social parallèle) → `OnboardingPage` immersif clair/sombre.
- `FirstStepsChecklistCard` à 4 étapes + bouton **Ignorer / Skip**.
- `LoginPage` : bouton retour supprimé, switcher Connexion/Inscription, cartes desktop, nettoyage du helper inutilisé `_valuePill`.
- Permissions demandées au bon moment (notifications après connexion, micro/stockage/photo à l'usage).

### B. Traduction bilingue FR / EN
- Fichiers JSON : `assets/l10n/fr.json` et `assets/l10n/en.json` (**2 801 clés FR / 2 801 clés EN**, `0` clé manquante, `0` vide).
- Détection auto au premier lancement uniquement (FR si appareil français, EN sinon), modifiable à l'écran de connexion et dans Paramètres, sauvegardée dans Supabase.

### C. Mode hors-ligne, Messagerie & Communauté
- Cache SWR + cache disque pour groupes, amis, conversations, pièces jointes téléchargées, dernières publications.
- Badges rouges de notifications corrigés (dédoublonnage `post_reaction`, cache par utilisateur, `markTargetAsRead`).
- Swipe droite pour répondre, réactions étendues, lecteur vocal avec barre de progression, statut en ligne, sons discrets, aperçu photo plein écran avec swipe bas.
- Cours organisables en dossiers synchronisés Supabase avec glisser-déposer corrigé (`Rect.overlaps`).
- Icône Windows 100 % transparente bord à bord (`assets/images/desktop_app_icon.png`, `windows/runner/resources/app_icon.ico`, `windows/runner/win32_window.cpp`).

### D. Console Admin dédiée
- `AdminCommandCenterPage` (`lib/features/admin/admin_command_center_page.dart`) & `AdminDashboardService` (`lib/core/services/admin_dashboard_service.dart`) : palette sobre unifiée, visiteurs actifs en temps réel, graphique 7 jours, annuaire membres (promouvoir/révoquer enseignant), supervision publications, signalements intégrés, gestion `app_releases` (avec `windows_url`).
- Section Admin retirée de `parametres_page.dart`.

### E. Système de mises à jour unifié & Notifications
- `lib/core/services/app_update_service.dart` :
  - Constantes : `siteBaseUrl = 'https://www.ngenou.top'`, `nouveautesUrl = 'https://www.ngenou.top/nouveautes'`, `currentVersionName = '2.0.0'`, `currentVersionCode = 13`.
  - Comparaison sémantique `major.minor.patch` d'abord, puis `version_code`.
  - Lecture compatible `release_features.body` **et** `description`.
- `lib/core/widgets/update_dialog.dart` : design clair/sombre (`context.colors`), logo Ngenou + badge mise à jour, bouton **« Mettre à jour »** redirigeant vers `https://www.ngenou.top/nouveautes`.
- Doublon mort `lib/core/services/update_dialog.dart` supprimé.
- `lib/core/services/social_notifications_service.dart` + `lib/features/social/notifications_page.dart` :
  - Notification virtuelle `app_update` injectée automatiquement en haut du centre de notifications et comptée dans le badge rouge non lu.
  - Visuel : **logo officiel Ngenou** dans cercle `#101B3A` (46×46) + petit badge circulaire `Icons.system_update_rounded` (20×20) en bas à droite.
  - État de lecture persisté par utilisateur & version (`markAsRead` gère les IDs `__app_update__:` sans appeler Postgres en UUID).
- `lib/core/services/schedule_notification_service.dart` : canal dédié `ngenou_updates_v1` (non supprimé par la maintenance des alarmes) + notification système Android/Linux ponctuelle par version ouvrant `/nouveautes`.

### F. Versioning & Pré-production
- Version **`2.0.0+13`** alignée dans :
  - `pubspec.yaml`
  - `lib/core/services/app_update_service.dart`
  - `installer/ngenou_setup.iss` (`OutputBaseFilename=Ngenou-{#AppVersion}-setup`, `AppURL=https://www.ngenou.top`, `*.dll` automatique incluant `record_windows_plugin.dll`).
- `android/app/src/main/AndroidManifest.xml` : `<queries>` `ACTION_VIEW` ajoutés pour `https`, `http`, `mailto`.
- `.gitignore` : autorise le suivi de `installer/ngenou_setup.iss` tout en ignorant `installer/output/`, `*.exe`, `*.zip`.
- Warnings `dart analyze` nettoyés (`login_page.dart`, `progression_provider.dart`, `create_project_wizard_page.dart`).

### G. CI/CD GitHub Actions (`Ngenou`)
- `.github/workflows/build-release.yml` :
  - Build **Windows** (`Ngenou-X.X.X-setup.exe`) → publié dans `Francko0237/Ngenou_Web` release **`Ngenou Windows`** (`tag_name: "1.1.2"`).
  - Build **Android** (APK universel signé `Ngenou-X.X.X.apk`) → publié dans `Francko0237/Ngenou_Web` release **`Ngenou android`** (`tag_name: "1.1.3"`). *(Déjà réussi en cloud : `Ngenou-2.0.0.apk`, 130 Mo !)*
  - Build **Linux** (`Ngenou-X.X.X-x86_64.AppImage`) → publié dans `Francko0237/Ngenou_Web` release **`Ngenou Linux`** (`tag_name: "linux"`).
  - Secrets GitHub configurés dans `Ngenou` : `WEB_RELEASE_TOKEN`, `KEYSTORE_BASE64`, `STORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`.

---

## 3. Tout ce qui a été réalisé dans `Ngenou_Web` (Site)

- **Connexion Google OAuth sur `/admin/login`** :
  - `lib/core/supabase/auth_repository.dart` (`signInWithGoogle()`)
  - `lib/features/admin/auth/admin_login_page.dart` (bouton Google, écoute `authStateChanges`, vérification `profiles.role == 'admin'`)
  - `lib/routes/app_router.dart` (redirection propre `?error=unauthorized`).
- **Support multi-images par fonctionnalité (jusqu'à 5 max, rétro-compatible dans `image_url`)** :
  - `lib/core/models/release_feature.dart` (encodage JSON array si 2–5 images, URL simple si 1 ; variable locale `final legacy` compatible Dart 3.0)
  - `lib/features/admin/release_form/admin_release_form_page.dart` (`allowMultiple: true`, compteur `X / 5`, suppression individuelle, badge `+N`)
  - `lib/features/public/nouveautes/nouveautes_page.dart` (galerie responsive + ouverture lightbox plein écran)
- **Nettoyage des noms de fichiers uploadés Supabase Storage (`InvalidKey 400`)** :
  - `lib/core/supabase/release_repository.dart` (`_sanitizeFileName` supprime accents, apostrophes, espaces).
- **Logos officiels des plateformes** :
  - Nouveau composant partagé : `lib/core/widgets/platform_logo.dart` (robot Android, fenêtre Windows 4 carreaux, pingouin Tux Linux)
  - Utilisé partout : `download_button.dart`, `admin_dashboard_page.dart`, `admin_release_form_page.dart`, `nouveautes_page.dart`.
- **Captures d'écran Android FR/EN `2.0.0` + Ancrage mockup** :
  - Nouvelles captures PNG ajoutées dans `assets/screenshots/Mobile/fr/` et `assets/screenshots/Mobile/en/` (9 chacun : `bilan`, `communaute`, `cours`, `decouvrir`, `ia_global`, `ia_global_2`, `lecture_cours`, `parametres`, `quotidien`).
  - `pubspec.yaml` déclare `assets/screenshots/Mobile/fr/` et `assets/screenshots/Mobile/en/`.
  - `lib/core/localization/app_strings.dart` : `mobileScreenshot(...)` + sous-titre Android `2.0.0` + légendes `tabMobile*Caption`.
  - `lib/features/public/home/home_page.dart` : `getTabs(...)` aligné avec les 4 modules Desktop `2.0.0` (Fil Découvrir, Communauté, Cours & Tuteur IA, Quotidien & Bilan).
  - `lib/core/widgets/phone_mockup.dart` & `lib/core/widgets/dual_phone_mockup.dart` : barre supérieure `#F6F7FB` / `#FFFFFF` sous la caméra poinçon + `BoxFit.fitWidth` aligné haut pour ne jamais couper le header ni la nav bar.
  - `lib/core/widgets/blur_placeholder_image.dart` : ajout de `onError` (affiche `Image introuvable` au lieu de boucler sur `Chargement…`).
  - `web/index.html`, `web/nouveautes.html`, `web/confidentialite.html` : preload mobile mis à jour vers `assets/screenshots/Mobile/fr/decouvrir.webp`.
- **Lightbox / Visionneuse plein écran tactile** :
  - `lib/core/widgets/mockup_lightbox.dart` : swipe gauche/droite (`PageView.builder`) entre les captures du groupe + swipe vers le bas fluide pour fermer + zoom indépendant par page (`panEnabled: _isZoomed`).
- **CI/CD GitHub Actions (`Ngenou_Web`)** :
  - `.github/workflows/deploy-web.yml` : convertit automatiquement `assets/screenshots/Mobile/**/*.png` → `.webp` (`cwebp -q 84 -m 6`), vérifie `Mobile/fr/`, `Mobile/en/` et `pubspec.yaml`, compile `flutter build web --release`, puis pousse les `.webp` + `build/web/` sur `main` avec `[skip ci]` pour déclencher Vercel automatiquement.

---

## 4. Configuration Supabase appliquée / à vérifier

1. **Architecture Admin** : **AUCUNE table `public.admin_users`** — tout repose sur `public.profiles.role = 'admin'` via `public.is_admin()`. *(Ne pas exécuter l'ancien `Ngenou_Web/supabase_migration.sql` qui contient un conflit Git et référence `admin_users`.)*
2. **Colonnes `public.release_features`** : `body TEXT NOT NULL DEFAULT ''` et `image_url TEXT` (+ `NOTIFY pgrst, 'reload schema';`).
3. **Bucket Storage `release-media`** : créé en public avec politiques RLS `SELECT` public et `INSERT/UPDATE/DELETE` réservés à `public.is_admin()`.
4. **Authentication → URL Configuration** :
   - **Site URL** : `https://www.ngenou.top`
   - **Redirect URLs** : inclut `https://www.ngenou.top/admin/login`, `https://www.ngenou.top/**`, `https://ngenou.top/**`, `http://localhost:3000/callback`, `http://localhost:*/**`, `http://127.0.0.1:*/**`, `io.supabase.ngenou://**`.
5. **Publication `2.0.0`** : `version_name = '2.0.0'`, `version_code = 13`, `force_update = true`, APK unique (`https://github.com/Francko0237/Ngenou_Web/releases/download/1.1.3/Ngenou-2.0.0.apk`, `130 MB`), Windows (`.../1.1.2/Ngenou-2.0.0-setup.exe`), Linux (`.../linux/Ngenou-2.0.0-x86_64.AppImage`). Dépublier/supprimer les anciennes `1.1.x`.

---

## 5. Sécurité — Incident virus sur le PC Windows

Le PC Windows était activement infecté par un virus modifiant les `.exe` (`aapt2.exe` +578 Ko, `C:\Windows\System32\vmcompute.exe`, Visual Studio `lib.exe`/`cl.exe`, `git.exe`, `node.exe`, `DeltaFra.exe` actif PID 12968, `BiShard86.exe`, kit DLL sideloading dans `AppData\Roaming\connector_executor_stabl\KVEFAQXSUYLFVNDNBCI\` avec tâche planifiée `hosthost_x86` et raccourci `foundationhost_i386.lnk`, Defender temps réel désactivé).

**Actions impératives après passage sur Linux :**
1. **Ne sauvegarder aucun `.exe`, `.dll`, `.bat`, `.ps1`, `.lnk`, `build/`, `.dart_tool/`, `.gradle/`** depuis Windows.
2. **Conserver uniquement** le code source propre + `D:\keystores\ngenou-release.jks` (+ fichier texte de mots de passe) + `android/key.properties`.
3. **Changer tous les mots de passe critiques** depuis Linux / téléphone (Google, GitHub, Supabase, Gmail) et **régénérer `WEB_RELEASE_TOKEN`** sur GitHub.
4. **Réinstaller Windows proprement** avec une clé USB créée depuis un ordinateur sain (pas ce Windows).
5. **Tester `Ngenou-2.0.0.apk`, `.AppImage` et `.exe`** uniquement depuis Linux / téléphone / VirusTotal (jamais décompressés sur l'ancien Windows infecté).

---

## 6. Points restants à vérifier sur Linux

1. Vérifier sur **`Francko0237/Ngenou_Web`** que :
   - `pubspec.yaml` déclare bien `assets/screenshots/Mobile/fr/` et `assets/screenshots/Mobile/en/`.
   - Tous les fichiers modifiés sont bien poussés (`release_feature.dart`, `release_repository.dart`, `platform_logo.dart`, `download_button.dart`, `admin_dashboard_page.dart`, `admin_release_form_page.dart`, `nouveautes_page.dart`, `app_strings.dart`, `home_page.dart`, `phone_mockup.dart`, `dual_phone_mockup.dart`, `blur_placeholder_image.dart`, `mockup_lightbox.dart`, `web/index.html`, `web/nouveautes.html`, `web/confidentialite.html`, `.github/workflows/deploy-web.yml`).
   - Les 9 PNG de `assets/screenshots/Mobile/fr/` et les 9 PNG de `en/` sont bien présents et convertis en `.webp` par `deploy-web.yml`.
2. Vérifier sur **`Francko0237/Ngenou`** que le code local `2.0.0+13` (avec `qfthojymggrpdxfhhzii.supabase.co` et `assets/l10n/`) est bien à jour sur `main`, puis lancer les jobs `build_windows`, `build_android` et `build_linux` depuis **Actions**.
3. Lancer `dart analyze` proprement sur Linux pour confirmer `0` erreur dans `Ngenou_Web` et `Ngenou`.
4. Nettoyer les marqueurs de conflit Git dans `Ngenou_Web/supabase_migration.sql` (ou le supprimer/remplacer par le schéma `profiles.role`).
5. Mettre à jour les liens Windows/Linux finaux dans `/admin` sur `https://www.ngenou.top` et vérifier `2.0.0` sur `/nouveautes`.

---

## 7. Prompt de reprise prêt à coller sur Linux

```text
Je reprends mon projet Ngenou 2.0.0+13 et Ngenou_Web sur Linux après avoir quitté un PC Windows infecté.
Lis d'abord le fichier NGENOU_HANDOFF_LINUX.md à la racine de Ngenou pour avoir tout l'historique et l'état exact.
Commençons par :
1. Vérifier git status et synchroniser les dépôts Ngenou et Ngenou_Web sur GitHub.
2. Lancer flutter analyze / dart analyze sur les deux projets pour vérifier qu'il n'y a aucune erreur.
3. Vérifier que les captures Mobile FR/EN de Ngenou_Web sont bien converties en WebP et affichées sur https://www.ngenou.top.
```

