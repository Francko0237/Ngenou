# Déploiement de la Edge Function `publish-release`

Cette Edge Function remplace l'ancienne clé `service_role` stockée en dur dans `tool/publish_release.dart`.

## 1. Régénérer la clé `service_role` exposée (obligatoire)

L'ancienne clé `service_role` a été committée dans l'historique Git de `tool/publish_release.dart`.

1. Va dans **Supabase Dashboard → Project Settings → API Keys**.
2. Régénère / révoque l'ancienne clé `service_role` (ou désactive l'ancienne clé legacy si tu utilises les nouvelles clés secrètes `sb_secret_...`).
3. Supabase met automatiquement à jour `SUPABASE_SERVICE_ROLE_KEY` dans le runtime des Edge Functions.

## 2. Configurer le secret `PUBLISH_RELEASE_TOKEN`

Génère un token aléatoire long (ex. sur Linux : `openssl rand -hex 32`) puis enregistre-le côté Supabase :

```bash
supabase login
supabase link --project-ref qfthojymggrpdxfhhzii
supabase secrets set PUBLISH_RELEASE_TOKEN=<TON_TOKEN_ALEATOIRE>
```

> Ne commit jamais ce token dans Git. Il peut être révoqué/rotaté à tout moment sans toucher à la clé `service_role`.

## 3. Déployer la Edge Function

```bash
supabase functions deploy publish-release --no-verify-jwt
```

> `--no-verify-jwt` est nécessaire pour permettre l'authentification par le header `x-publish-token`. La fonction vérifie strictement côté serveur soit `x-publish-token` (comparaison en temps constant), soit un JWT utilisateur valide appartenant à un compte `profiles.role = 'admin'`.

## 4. Utiliser `tool/publish_release.dart`

```bash
export PUBLISH_RELEASE_TOKEN="<TON_TOKEN_ALEATOIRE>"
dart run tool/publish_release.dart \
  --title="Ngenou 2.0.0" \
  --notes="Description des nouveautés"
```

Pour tester sans rien écrire dans Supabase :
```bash
dart run tool/publish_release.dart --dry-run
```

## 5. Vérifier les logs

```bash
supabase functions logs publish-release --tail
```
