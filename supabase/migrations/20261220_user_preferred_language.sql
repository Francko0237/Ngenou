-- ==============================================================================
-- NGENOU - PRÉFÉRENCE DE LANGUE UTILISATEUR (fr / en)
-- Date: 2026-12-20
-- À exécuter dans le SQL Editor de Supabase
-- ==============================================================================

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS preferred_language TEXT
    CHECK (preferred_language IN ('fr', 'en'));

COMMENT ON COLUMN public.profiles.preferred_language IS
    'Langue préférée de l''utilisateur (fr ou en), synchronisée sur tous ses appareils';
