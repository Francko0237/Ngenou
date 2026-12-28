# Publication gratuite de Ngenou sur le Microsoft Store (.msix)

Le **Microsoft Store** signe automatiquement et **gratuitement** ton application : aucune alerte Windows SmartScreen pour les utilisateurs qui l'installent depuis le Store.

## 1. Créer un compte développeur gratuit (Partner Center)

1. Va sur [Microsoft Store Developer Portal](https://partner.microsoft.com/dashboard/apps-and-games/overview).
2. Choisis un compte **Individuel** (gratuit pour les développeurs individuels).
3. Valide ton identité (pièce d'identité + email).

## 2. Réserver le nom « Ngenou » et récupérer les 3 identifiants

1. Dans Partner Center : **Apps and games → New product → MSIX or PWA app**.
2. Réserve le nom **`Ngenou`**.
3. Ouvre **Product management → Product identity** et copie exactement :
   - **Package/Identity/Name** → `MS_STORE_IDENTITY_NAME`
   - **Package/Identity/Publisher** (`CN=...`) → `MS_STORE_PUBLISHER`
   - **Package/Properties/PublisherDisplayName** → `MS_STORE_PUBLISHER_DISPLAY_NAME`

## 3. Ajouter les 3 secrets dans GitHub

Dans `Francko0237/Ngenou` → **Settings → Secrets and variables → Actions → New repository secret** :

| Nom du secret | Valeur (copiée depuis Partner Center) |
|---|---|
| `MS_STORE_IDENTITY_NAME` | `Package/Identity/Name` |
| `MS_STORE_PUBLISHER` | `Package/Identity/Publisher` (`CN=...`) |
| `MS_STORE_PUBLISHER_DISPLAY_NAME` | `Package/Properties/PublisherDisplayName` |

## 4. Générer le fichier `.msix` dans le cloud GitHub

1. Va dans **Actions → Build Ngenou Releases (Windows, Android, Linux) → Run workflow**.
2. Coche **`build_msix`** (tu peux décocher les autres si tu ne veux que le `.msix`).
3. À la fin du build, télécharge l'artifact **`Ngenou-Microsoft-Store-MSIX`**.
4. Décompresse le ZIP pour récupérer **`Ngenou-2.0.0.msix`**.

> Le `.msix` n'est **pas** publié dans les GitHub Releases publiques : il est volontairement non signé et doit être envoyé uniquement sur Partner Center (Microsoft le signe automatiquement lors de la certification).

## 5. Publier sur le Microsoft Store

1. Dans Partner Center → **Start your submission → Packages**, envoie **`Ngenou-2.0.0.msix`**.
2. Complète : captures d'écran PC, description FR/EN, catégorie (*Education*), classification d'âge, politique de confidentialité (`https://www.ngenou.top/confidentialite`).
3. Clique sur **Submit to the Store** (validation généralement en 1 à 3 jours).

## Note importante sur les numéros de version

Le Microsoft Store exige **4 chiffres** se terminant par `.0` (ex. `2.0.0.0`, `2.0.1.0`). Le workflow GitHub ajoute automatiquement `.0` à partir du numéro `version:` dans `pubspec.yaml`.
