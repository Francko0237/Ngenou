-- Migration: Ajouter les empreintes SHA-256 pour la vérification d'intégrité des mises à jour dans l'app
-- Date: 2026-12-31

ALTER TABLE public.app_releases
  ADD COLUMN IF NOT EXISTS apk_sha256 text,
  ADD COLUMN IF NOT EXISTS windows_sha256 text,
  ADD COLUMN IF NOT EXISTS linux_sha256 text;
