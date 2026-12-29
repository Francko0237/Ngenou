BEGIN;

-- 1. Table dédiée aux seules colonnes publiques (aucune donnée sensible : pas de phone, ai_pro_quota, preferred_language)
CREATE TABLE IF NOT EXISTS public.profiles_public (
    id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    username TEXT,
    bio TEXT,
    avatar_url TEXT,
    interests TEXT[] NOT NULL DEFAULT '{}'::text[],
    role TEXT NOT NULL DEFAULT 'student',
    school_level TEXT,
    is_verified BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

ALTER TABLE public.profiles_public ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.profiles_public FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.profiles_public TO anon, authenticated;

DROP POLICY IF EXISTS "Lecture publique des profils publics" ON public.profiles_public;
CREATE POLICY "Lecture publique des profils publics"
    ON public.profiles_public FOR SELECT
    TO anon, authenticated
    USING (true);

-- 2. Backfill des lignes existantes depuis public.profiles
INSERT INTO public.profiles_public (
    id, username, bio, avatar_url, interests, role, school_level, is_verified, created_at
)
SELECT
    p.id, p.username, p.bio, p.avatar_url,
    COALESCE(p.interests, '{}'::text[]),
    COALESCE(p.role, 'student'),
    p.school_level,
    COALESCE(p.is_verified, false),
    p.created_at
FROM public.profiles p
ON CONFLICT (id) DO UPDATE SET
    username     = EXCLUDED.username,
    bio          = EXCLUDED.bio,
    avatar_url   = EXCLUDED.avatar_url,
    interests    = EXCLUDED.interests,
    role         = EXCLUDED.role,
    school_level = EXCLUDED.school_level,
    is_verified  = EXCLUDED.is_verified,
    created_at   = EXCLUDED.created_at;

-- 3. Trigger de synchronisation automatique profiles -> profiles_public
--    (SET search_path = '' et REVOKE EXECUTE pour ne créer aucune nouvelle alerte advisor)
CREATE OR REPLACE FUNCTION public.sync_profiles_public()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        DELETE FROM public.profiles_public WHERE id = OLD.id;
        RETURN OLD;
    END IF;

    INSERT INTO public.profiles_public (
        id, username, bio, avatar_url, interests, role, school_level, is_verified, created_at
    )
    VALUES (
        NEW.id,
        NEW.username,
        NEW.bio,
        NEW.avatar_url,
        COALESCE(NEW.interests, '{}'::text[]),
        COALESCE(NEW.role, 'student'),
        NEW.school_level,
        COALESCE(NEW.is_verified, false),
        NEW.created_at
    )
    ON CONFLICT (id) DO UPDATE SET
        username     = EXCLUDED.username,
        bio          = EXCLUDED.bio,
        avatar_url   = EXCLUDED.avatar_url,
        interests    = EXCLUDED.interests,
        role         = EXCLUDED.role,
        school_level = EXCLUDED.school_level,
        is_verified  = EXCLUDED.is_verified,
        created_at   = EXCLUDED.created_at;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_profiles_public() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_sync_profiles_public ON public.profiles;
CREATE TRIGGER trg_sync_profiles_public
    AFTER INSERT OR UPDATE OR DELETE ON public.profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.sync_profiles_public();

-- 4. Recréer la vue public.public_profiles en security_invoker = true
--    (mêmes 11 colonnes, mêmes noms/types, mêmes expressions)
CREATE OR REPLACE VIEW public.public_profiles
WITH (security_invoker = true) AS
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
FROM public.profiles_public p;

REVOKE ALL ON public.public_profiles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.public_profiles TO anon, authenticated;

COMMIT;

NOTIFY pgrst, 'reload schema';
