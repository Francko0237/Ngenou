-- ==============================================================================
-- ÉTAPE 0 (SUITE) : JUSTIFICATIFS ENSEIGNANT & BUCKET PRIVÉ
-- Date: 2026-12-07
-- ==============================================================================

-- 1. Ajouter les colonnes de justificatif sur teacher_requests
ALTER TABLE public.teacher_requests
    ADD COLUMN IF NOT EXISTS document_path TEXT,
    ADD COLUMN IF NOT EXISTS document_name TEXT;

-- 2. Créer le bucket privé 'teacher-verifications' (max 5 Mo, images + PDF)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'teacher-verifications',
    'teacher-verifications',
    false,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
    public = false,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

-- 3. RLS sur storage.objects pour 'teacher-verifications'
-- Chaque utilisateur ne peut déposer/lire que dans son dossier <user_id>/...
-- Les administrateurs (is_admin()) peuvent lire tous les justificatifs.
DROP POLICY IF EXISTS "Demandeur dépose son justificatif enseignant" ON storage.objects;
CREATE POLICY "Demandeur dépose son justificatif enseignant"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'teacher-verifications'
        AND auth.uid()::text = (storage.foldername(name))[1]
    );

DROP POLICY IF EXISTS "Demandeur ou admin lit justificatif enseignant" ON storage.objects;
CREATE POLICY "Demandeur ou admin lit justificatif enseignant"
    ON storage.objects FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'teacher-verifications'
        AND (
            auth.uid()::text = (storage.foldername(name))[1]
            OR public.is_admin()
        )
    );

DROP POLICY IF EXISTS "Demandeur ou admin supprime justificatif enseignant" ON storage.objects;
CREATE POLICY "Demandeur ou admin supprime justificatif enseignant"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'teacher-verifications'
        AND (
            auth.uid()::text = (storage.foldername(name))[1]
            OR public.is_admin()
        )
    );
