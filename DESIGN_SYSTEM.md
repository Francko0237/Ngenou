# Guide du Système de Design — Ngenou

Ce document décrit les tokens et composants partagés à utiliser pour toutes les pages de Ngenou.

---

## 1. Règles strictes (Garde-fous)

1. **Aucune couleur codée en dur** dans les pages (`Color(0x...)`, `Colors.grey`, `Colors.black54`, `Colors.white70`). Toujours passer par `context.colors` ou `Theme.of(context).colorScheme`.
2. **Aucun `TextStyle` codé en dur** (`TextStyle(fontSize: ..., fontWeight: ...)`). Toujours utiliser `context.text` (`headlineMedium`, `titleLarge`, `titleMedium`, `titleSmall`, `bodyLarge`, `bodyMedium`, `bodySmall`, `labelLarge`, `labelSmall`) et `.copyWith(color: ...)` si besoin.
3. **Aucun rayon ou espacement arbitraire** : utiliser `AppSpacing` (`xs`, `sm`, `md`, `lg`, `xl`, `cardPadding`) et `AppRadius` (`sm`, `chip`, `button`, `input`, `bubble`, `card`, `sheet`, `pill`).
4. **Responsive centralisé** : ne jamais écrire `MediaQuery.sizeOf(context).width >= 1024` directement dans une page ; utiliser `context.isMobile`, `context.isDesktop`, `context.isLargeDesktop` et `AppBreakpoints`.
5. **Feuilles & Dialogues** : toujours ouvrir les modales avec `showAppModalBottomSheet` + `AppBottomSheet` pour bénéficier automatiquement du tiroir mobile et du dialogue centré desktop.

---

## 2. Tokens disponibles (`import 'package:ngenou/core/design/design_system.dart';`)

### Couleurs (`context.colors`)
- **Accent** : `primary`, `primaryContainer`, `onPrimary`
- **Surfaces** : `background`, `cardSurface`, `cardSurfaceEnd`, `elevatedSurface`, `subtleSurface`
- **Textes** : `textPrimary`, `textSecondary`, `textDisabled`
- **Bordures** : `border`, `divider`
- **Sémantique** : `success`, `error`, `warning`, `info`, `questionBadge`

### Typographie (`context.text`)
- `headlineMedium` : titre de page (`24 px`, w800)
- `titleLarge` : titre de section / feuille (`18 px`, w800)
- `titleMedium` : titre de carte / publication (`17 px`, w600)
- `titleSmall` : nom auteur / sous-titre fort (`14.5 px`, w700)
- `bodyLarge` : corps principal (`14.2 px`, w400, interligne `1.5`)
- `bodyMedium` : corps secondaire (`13 px`, `textSecondary`)
- `bodySmall` : métadonnées / légende (`11.5 px`, `textSecondary`)
- `labelLarge` / `labelSmall` : boutons, onglets, badges

### Espacements, Rayons, Durées, Ombres
- `AppSpacing` : `xs (4)`, `sm (8)`, `md (16)`, `lg (24)`, `xl (32)`, `cardPadding (18)`
- `AppRadius` : `sm (8)`, `chip (12)`, `button (14)`, `input (14)`, `bubble (16)`, `card (20)`, `sheet (24)`, `pill (999)`
- `AppDurations` : `fast (120 ms)`, `normal (180 ms)`, `slow (240 ms)`
- `AppShadows` : `cardLight`, `cardDarkHover`, `desktopDialog`, `bottomNav`
- `AppBrandPalette` : couleurs de marque des surfaces illustratives (dégradés d'onboarding `welcomeGradient`…`launchGradient`, `onGradient`/`onGradientMuted` pour le contenu sur dégradé, `onLightSurface`, accents d'illustration, `shadow`). À utiliser uniquement quand le fond n'est pas une surface du thème.

---

## 3. Composants partagés (`lib/core/widgets/`)

- `AppCard` : carte standard (hover desktop, ombre douce en clair, bordure + dégradé en sombre).
- `AppBottomSheet` / `showAppModalBottomSheet` : feuille mobile / dialogue centré desktop.
- `AppButton` : bouton (`AppButtonVariant.primary`, `tonal`, `text`, `outlined`, option `pill`, `fullWidth`, `loading`, `color` pour une teinte sémantique).
- `AppChip` & `AppBadge` : chips sélectionnables et badges sémantiques (`AppSemanticTone`).
- `UserAvatar` : avatar circulaire sans double contour avec repli initiale coloré (URL réseau ou `imageBytes` local).
- `AppTabBar` : onglets en pilules animés.
- `AppTextField` / `AppTextFormField` : champ texte unifié (`subtleSurface`, rayon `14 px`). `AppTextFormField` gère les `Form` : `validator`, `inputFormatters`, `textAlign`, `maxLength` (+ `showCounter`), `style` d'appoint et `obscureText`.
- `AppSwitchTile` : ligne d'option avec icône teintée et `Switch`.
- `AppSettingsTile` : ligne de paramètre (pastille d'icône teintée, titre, sous-titre, chevron / action à droite).
- `AppSectionLabel` : intitulé de section uppercase lettré avec barre d'accent.
- `AppEmptyState` : état vide avec icône, titre, sous-titre et action optionnelle.
- `AppSkeleton` : shimmer de chargement léger.
- `AppSectionHeader` : titre de section + sous-titre + action.
- `AppPageScaffold` : gabarit responsive mobile 1 colonne / desktop avec barre latérale et largeur max `720 px`.
