-- Ajout des colonnes de traduction anglaise automatique (FR -> EN)
-- Les captures d'écran (`release_features.image_url`) restent partagées entre les deux langues.

ALTER TABLE public.app_releases
  ADD COLUMN IF NOT EXISTS title_en text,
  ADD COLUMN IF NOT EXISTS notes_en text;

ALTER TABLE public.release_features
  ADD COLUMN IF NOT EXISTS title_en text,
  ADD COLUMN IF NOT EXISTS body_en text;
²