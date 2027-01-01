<div align="center">

<img src="assets/images/logo.png" alt="Ngenou Logo" width="100" />

# Ngenou

**Application d'étude tout-en-un : cours hors-ligne, entraide étudiante, groupes, planning & tuteur IA**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10+-0175C2?logo=dart)](https://dart.dev)
[![Version](https://img.shields.io/badge/Version-2.5.2-brightgreen)](https://www.ngenou.top/nouveautes)
[![Plateformes](https://img.shields.io/badge/Android%20%7C%20Windows%20%7C%20Linux-multiplateforme-3CC8E8)](https://www.ngenou.top)
[![Langues](https://img.shields.io/badge/Langues-FR%20%7C%20EN%20%7C%20ES%20%7C%20DE%20%7C%20AR%20%7C%20HI%20%7C%20PT%20%7C%20ZH-F0B93A)](https://www.ngenou.top)
[![Backend](https://img.shields.io/badge/Supabase%20%2B%20Cloudflare%20R2-hybride-3ECF8E)](https://supabase.com)
[![Licence](https://img.shields.io/badge/Licence-Propri%C3%A9taire-red)](#licence)

🌐 **Site officiel** : [www.ngenou.top](https://www.ngenou.top) · 🆕 **Nouveautés** : [www.ngenou.top/nouveautes](https://www.ngenou.top/nouveautes) · 🔒 **Confidentialité** : [www.ngenou.top/confidentialite](https://www.ngenou.top/confidentialite)

</div>

---

## Présentation

**Ngenou** est une application éducative multilingue (**8 langues : français, anglais, espagnol, allemand, arabe (RTL), hindi, portugais, chinois simplifié**) conçue pour les élèves et étudiants du **primaire à l'enseignement supérieur**, sur **Android**, **Windows** et **Linux**. Elle réunit dans un seul espace hors-ligne d'abord (*Offline-First*) : cours structurés, dossiers de révision, réseau social d'entraide, groupes d'étude, messagerie enrichie, emploi du temps avec alarmes, défis quotidiens et tuteur pédagogique **Ngenou IA**.

> Le nom « Ngenou » signifie **intelligence**.

### Modèle économique & Feuille de route
- **Gratuit aujourd'hui** : accès complet aux fonctionnalités d'étude, à **Ngenou IA Flash illimité** et à un quota quotidien **Pro**. Des formules ou options **premium optionnelles** pourront être proposées ultérieurement en toute transparence, sans frais cachés.
- **Mineurs & Espace Parents** : utilisation autonome dès **13 ans** ; les élèves du primaire utilisent l'application sous la supervision d'un parent ou d'un enseignant. La **v2.1.0** intègre un **Espace Parent** dédié (liaison sécurisée par code élève unique à 10 chiffres et suivi multi-enfants).

---

## Fonctionnalités principales (v2.5.2)

### 🌐 Réseau social d'entraide & Groupes d'étude
- Fil **Découvrir** pour publier des questions, astuces et ressources pédagogiques
- Commentaires, réactions, favoris hors-ligne, profils publics, abonnements et amitiés
- **Groupes d'étude** avec gouvernance (rôles, invitations, demandes d'adhésion, ressources et tâches partagées)
- Modération intégrée : signalement de contenus et blocage d'utilisateurs

### 💬 Messagerie privée & de groupe
- Réponse en glissant un message (*swipe-to-reply*), réactions emoji, statuts de réception
- Partage de **messages vocaux**, d'**images optimisées** (compression automatique équilibrée) et de **documents PDF** (jusqu'à **5 Mo** par fichier)
- File d'attente hors-ligne et cache disque local des médias consultés

### 🤖 Ngenou IA (tuteur pédagogique socratique)
- Passerelle sécurisée via Edge Function Supabase (`ia-proxy` / DeepSeek) — aucune clé exposée côté client
- **Assistant personnel avec outils locaux** (v2.2.0) : vérification à la demande du planning, des créneaux libres, de la progression, des plans/contenus de leçons, des projets et des défis (dans le Chat Global et le tuteur de leçon) avec **cartes interactives d'ajout au planning en 1 clic** et verrouillage de langue sur les **8 langues**
- **Mode Flash illimité** + **Mode Pro** avec quota journalier serveur
- Dictée vocale (*Speech-to-Text*), synthèse audio (*Text-to-Speech*) et lecture OCR de documents
- Génération de cours, projets de révision et défis adaptés au niveau scolaire, à la langue (8 langues) et à **3 styles pédagogiques** (Révision flash avec flashcards, Compréhension approfondie, Culture & curiosité) avec QCM interactifs en flashcards

### 📚 Cours hors-ligne, Dossiers & Interpréteur algorithmique
- Catalogue intégré, cours personnalisés, **partage interne de cours** (téléchargement avant lecture) et **dossiers de cours** synchronisés
- **Catalogue public enrichi par matière** avec validation administrateur des nouvelles matières proposées
- **Espace Enseignant** en onglet dédié (demande et vérification de profil enseignant, publication et édition de cours)
- **Espace Parent** (code élève unique à 10 chiffres, suivi multi-enfants de la progression)
- Cartes de cours modernisées (PC & mobile) avec détection automatique multilingue des icônes SVG et affichage soigné des couvertures
- Interpréteur complet de pseudo-code (lexer, parser, AST, exécution, débogueur pas-à-pas)
- Extensions légères **Ngenou Assets** installables à la demande

### 📅 Planning, Défis, Projets & Bilinguisme
- Emploi du temps hebdomadaire avec rappels/alarmes locaux et export PDF
- Défis quotidiens, séries de jours (*streak*), XP et badges
- Projets et tâches de révision (avec widget d'accueil Android)
- Application **multilingue (8 langues : FR, EN, ES, DE, AR avec support RTL, HI, PT, ZH)** avec **détection automatique de la langue système** et préférence synchronisée au compte
- **Mises à jour intégrées dans l'app (v2.3.0+)** : barre de progression et taille de téléchargement en direct, contrôle de version installée (avec option de rétrogradation), vérification de taille exacte et signature binaire, bascule R2 → GitHub, installation native et redémarrage automatique (PC/Linux) + notifications persistantes
- **Signature sonore profonde & moderne (v2.3.1)** : pack complet de 24 sons WAV 44,1 kHz (graves, feutrés et immersifs), canaux de notifications Android dédiés par type, interrupteur **« Sons de l'application »** dans les paramètres, lecture audio fiable sur desktop et rendu **emojis couleur** partout dans l'application
- **Jeux éducatifs téléchargeables (v2.4.0)** : **17 jeux légers** sur **5 moteurs** (*Snake Math* organique avec changement de décor tous les 100 pts, *2048* fluide avec annulation, *Mot Express* chrono, *Duo Mémoire*, *Reflex Calcul Blitz*) téléchargés depuis `www.ngenou.top/games` (miroir `Assets-Ngenou`), déblocage cumulatif par niveau, illustrations vectorielles uniques, **points sans plafond journalier** (prêts pour le classement mondial) + correctif de persistance de session Supabase
- **Notifications temps réel & design épuré (v2.4.1)** : activation Supabase Realtime sur `notifications`, `friendships` et `group_invitations`, bannières système propres avec aperçu média et routage au clic, et cartes de notifications redesignées (barre d'accent latérale, hiérarchie claire, mise en page centrée PC)
- **Jeux éducatifs optimisés pour PC (v2.4.2)** : disposition 2 colonnes fluide et sans défilement sur les 5 moteurs (*Snake Math*, *2048*, *Mot Express*, *Duo Mémoire*, *Reflex Calcul Blitz*), raccourcis clavier complets (`↑↓←→ / WASD`, `Space`, `Z`, `A–Z / Backspace`, `1–4`), D-pad mobile masqué sur desktop et catalogue élargi (`4 colonnes`)
- **Appels audio & vidéo (v2.5.0)** : appels temps réel (WebRTC mesh + signalisation Supabase Realtime + STUN Cloudflare) dans les **tchats privés** et les **groupes**, invitation en direct pendant un appel simple pour passer en multi-participants sans raccrocher, bannière d'appel entrant globale, pilule flottante minimisée et support complet des 8 langues
- **Fiabilité des appels façon WhatsApp (v2.5.1)** : correctif RLS critique sur le lancement d'appel, sonnerie d'attente **20 s** avec coupure automatique et notification **appel manqué** côté serveur, bannière/notification système à la réception et affichage clair des erreurs
- **Appels web ultra-légers & historique en tchat (v2.5.2)** : retrait de `flutter_webrtc` pour conserver une app compacte (~44 Mo Android, ~18 Mo Windows, ~20 Mo Linux), salle WebRTC temps réel dédiée sur `www.ngenou.top/call` (vidéo distante corrigée, multi-participants, lien d'invitation), correctif d'overlay entrant et affichage des **appels manqués/refusés directement dans le tchat**

---

## Architecture & Stack Technique

| Couche | Technologies |
|---|---|
| **Client** | Flutter 3.x + Dart 3.10+ (`material_ui`, `provider`, `go_router`) |
| **Stockage local (Offline-First)** | `sqflite` (SQLite), `shared_preferences`, cache disque médias & JSON |
| **Backend & Sécurité** | **Supabase** (PostgreSQL + RLS strict, Auth e-mail/Google OAuth, Storage pour `avatars`, `group-logos` et `teacher-verifications`) |
| **Stockage médias & releases** | **Cloudflare R2** (`ngenou-media` via `media.ngenou.top` & Worker authentifié `upload.ngenou.top`, **5 Mo max**, compression d'images ; `ngenou-releases` via `dl.ngenou.top` avec miroir **GitHub Releases**) |
| **Edge Functions Supabase** | `ia-proxy` (passerelle DeepSeek), `publish-release` (publication sécurisée), `translate-release` (traduction auto FR → EN), `send-welcome-email` |
| **CI/CD & Packaging** | **GitHub Actions** ([`.github/workflows/build-release.yml`](.github/workflows/build-release.yml)) : APK Android universel 32+64 bits (~43,7 Mo), installateur Windows `.exe` (Inno Setup), paquet Microsoft Store `.msix`, paquet Linux |

### Organisation du dépôt

```text
Ngenou/
├── lib/
│   ├── algo_interpreter/       # Lexer, parser, interpréteur & débogueur pseudo-code
│   ├── core/                   # Config, base SQLite, modèles, services (R2, Supabase, IA, MAJ), l10n
│   ├── features/               # Accueil, auth, social, chat, groupes, cours, IA, planning, défis, enseignant, paramètres
│   └── modules/                # Matières et registre pédagogique
├── assets/
│   ├── l10n/                   # Traductions complètes en 8 langues (fr, en, es, de, ar, hi, pt, zh)
│   ├── images/                 # Logos et ressources optimisées
│   └── icons/                  # Icônes SVG réellement utilisées
├── cloudflare/
│   └── ngenou-media-upload/    # Worker Cloudflare d'upload R2 authentifié (JWT Supabase, 5 Mo max)
├── supabase/
│   ├── functions/              # Edge Functions (ia-proxy, publish-release, translate-release, send-welcome-email)
│   └── migrations/             # Migrations SQL (RLS, social, groupes, traductions, analytics)
├── installer/                  # Scripts Inno Setup & guide Microsoft Store MSIX
└── tool/                       # Outils internes (ex: publish_release.dart)
```

---

## Développement local

### Prérequis
- Flutter SDK `>= 3.10.0`
- Android Studio / VS Code (avec extensions Flutter & Dart)
- Appareil Android (API 21+), environnement Windows ou Linux Desktop

```bash
git clone https://github.com/Francko0237/Ngenou.git
cd Ngenou
flutter pub get
flutter run
```

### Build Android Release (universel 32 + 64 bits)
Les builds officiels sont générés automatiquement via **GitHub Actions → `Build Ngenou Releases`** (Android APK universel optimisé, Windows `.exe` / `.msix`, Linux), puis publiés sur **Cloudflare R2** (`dl.ngenou.top`) et en miroir sur **GitHub Releases**.

---

## Téléchargement

| Plateforme | Lien officiel |
|---|---|
| 🌐 **Site officiel (téléchargement direct)** | [www.ngenou.top](https://www.ngenou.top) |
| 🆕 **Historique des versions & nouveautés** | [www.ngenou.top/nouveautes](https://www.ngenou.top/nouveautes) |
| 📦 **Miroir GitHub Releases** | [github.com/Francko0237/Ngenou_Web/releases](https://github.com/Francko0237/Ngenou_Web/releases) |

> **Version actuelle** : `2.5.2` — Android 5.0+ (API 21+, APK universel 32/64 bits ~44,7 Mo), Windows & Linux.

---

## Signalement de bugs & Suggestions

Vous rencontrez un bug, une erreur de traduction ou avez une idée d'amélioration ?

- 🐛 **Ouvrir un ticket GitHub** : [github.com/Francko0237/Ngenou/issues](https://github.com/Francko0237/Ngenou/issues) *(précisez la version, la plateforme Android/Windows/Linux, la langue et les étapes pour reproduire)*
- 📧 **Support & Protection des données** : `support@ngenou.top`

---

## Projets liés

| Projet | Description | Lien |
|---|---|---|
| **Ngenou Web** | Site vitrine, page `/nouveautes` bilingue, console `/admin` & proxy de téléchargement | [github.com/Francko0237/Ngenou_Web](https://github.com/Francko0237/Ngenou_Web) |

---

## Licence

Ce dépôt et l'application **Ngenou** sont sous **licence propriétaire**.  
**© 2024–2026 Ngenou — Yamga Mokube Franck Daniel. Tous droits réservés.**  
Toute reproduction, redistribution ou utilisation commerciale sans autorisation écrite préalable est interdite.

<div align="center">

**Ngenou** — *Apprends · Progresse · Maîtrise*

</div>
