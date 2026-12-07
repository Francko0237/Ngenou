-- ==============================================================================
-- ÉTAPE 1 : PROFILS PUBLICS CONSULTABLES, AVATARS & ABONNEMENTS ASYMÉTRIQUES
-- Date: 2026-12-07
-- ==============================================================================

-- 1. ENRICHIR public.profiles (bio, centres d'intérêt, badge vérifié)
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS bio TEXT,
    ADD COLUMN IF NOT EXISTS interests TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS is_verified BOOLEAN NOT NULL DEFAULT false;

-- Synchroniser is_verified pour les enseignants/admins existants
UPDATE public.profiles
SET is_verified = true
WHERE role IN ('teacher', 'admin') AND is_verified = false;

-- Mettre à jour review_teacher_request pour activer aussi is_verified = true
CREATE OR REPLACE FUNCTION public.review_teacher_request(
    p_request_id UUID,
    p_approve BOOLEAN,
    p_note TEXT DEFAULT NULL
)
RETURNS VOID AS $$
DECLARE
    v_user_id UUID;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Action réservée aux administrateurs';
    END IF;

    SELECT user_id INTO v_user_id
    FROM public.teacher_requests
    WHERE id = p_request_id AND status = 'pending';

    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Demande introuvable ou déjà traitée';
    END IF;

    UPDATE public.teacher_requests
    SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        reviewed_by = auth.uid(),
        review_note = p_note,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_request_id;

    IF p_approve THEN
        UPDATE public.profiles
        SET role = 'teacher',
            is_verified = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_user_id;
    END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- 2. TABLE DES ABONNEMENTS ASYMÉTRIQUES (user_follows)
CREATE TABLE IF NOT EXISTS public.user_follows (
    follower_id  UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    following_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (follower_id, following_id),
    CONSTRAINT user_follows_no_self_follow CHECK (follower_id <> following_id)
);

CREATE INDEX IF NOT EXISTS idx_user_follows_follower ON public.user_follows(follower_id);
CREATE INDEX IF NOT EXISTS idx_user_follows_following ON public.user_follows(following_id);

ALTER TABLE public.user_follows ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture des abonnements pour utilisateurs connectés" ON public.user_follows;
CREATE POLICY "Lecture des abonnements pour utilisateurs connectés"
    ON public.user_follows FOR SELECT
    TO authenticated
    USING (true);

DROP POLICY IF EXISTS "S'abonner à un utilisateur" ON public.user_follows;
CREATE POLICY "S'abonner à un utilisateur"
    ON public.user_follows FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = follower_id AND follower_id <> following_id);

DROP POLICY IF EXISTS "Se désabonner d'un utilisateur" ON public.user_follows;
CREATE POLICY "Se désabonner d'un utilisateur"
    ON public.user_follows FOR DELETE
    TO authenticated
    USING (auth.uid() = follower_id);

-- 3. VUE PUBLIQUE SÉCURISÉE public_profiles (zéro donnée sensible : pas de phone ni ai_pro_quota)
CREATE OR REPLACE VIEW public.public_profiles AS
SELECT
    p.id,
    COALESCE(NULLIF(TRIM(p.username), ''), 'Apprenant') AS username,
    p.bio,
    p.avatar_url,
    p.interests,
    p.role,
    p.school_level,
    (p.is_verified OR p.role IN ('teacher', 'admin')) AS is_verified,
    p.created_at,
    (SELECT COUNT(*)::INT FROM public.user_follows f WHERE f.following_id = p.id) AS followers_count,
    (SELECT COUNT(*)::INT FROM public.user_follows f WHERE f.follower_id = p.id) AS following_count
FROM public.profiles p;

GRANT SELECT ON public.public_profiles TO anon, authenticated;

-- 4. BUCKET STORAGE 'avatars' (public en lecture, max 2 Mo, images uniquement)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'avatars',
    'avatars',
    true,
    2097152,
    ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 2097152,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

DROP POLICY IF EXISTS "Lecture publique des avatars" ON storage.objects;
CREATE POLICY "Lecture publique des avatars"
    ON storage.objects FOR SELECT
    TO anon, authenticated
    USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Utilisateur dépose son avatar" ON storage.objects;
CREATE POLICY "Utilisateur dépose son avatar"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'avatars'
        AND auth.uid()::text = (storage.foldername(name))[1]
    );

DROP POLICY IF EXISTS "Utilisateur modifie son avatar" ON storage.objects;
CREATE POLICY "Utilisateur modifie son avatar"
    ON storage.objects FOR UPDATE
    TO authenticated
    USING (
        bucket_id = 'avatars'
        AND auth.uid()::text = (storage.foldername(name))[1]
    )
    WITH CHECK (
        bucket_id = 'avatars'
        AND auth.uid()::text = (storage.foldername(name))[1]
    );

DROP POLICY IF EXISTS "Utilisateur supprime son avatar" ON storage.objects;
CREATE POLICY "Utilisateur supprime son avatar"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'avatars'
        AND auth.uid()::text = (storage.foldername(name))[1]
    );
