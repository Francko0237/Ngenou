-- ==============================================================================
-- ÉTAPE 2 : PUBLICATIONS, RÉACTIONS, COMMENTAIRES, MODÉRATION & ENREGISTREMENTS
-- Date: 2026-12-07
-- ==============================================================================

-- 1. TABLE DES BLOCAGES BIDIRECTIONNELS (user_blocks)
CREATE TABLE IF NOT EXISTS public.user_blocks (
    blocker_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (blocker_id, blocked_id),
    CONSTRAINT user_blocks_no_self CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocker ON public.user_blocks(blocker_id);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked ON public.user_blocks(blocked_id);

ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Voir ses propres blocages" ON public.user_blocks;
CREATE POLICY "Voir ses propres blocages"
    ON public.user_blocks FOR SELECT
    TO authenticated
    USING (auth.uid() = blocker_id OR auth.uid() = blocked_id);

DROP POLICY IF EXISTS "Bloquer un utilisateur" ON public.user_blocks;
CREATE POLICY "Bloquer un utilisateur"
    ON public.user_blocks FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = blocker_id AND blocker_id <> blocked_id);

DROP POLICY IF EXISTS "Débloquer un utilisateur" ON public.user_blocks;
CREATE POLICY "Débloquer un utilisateur"
    ON public.user_blocks FOR DELETE
    TO authenticated
    USING (auth.uid() = blocker_id);

-- Helper : vérifie s'il existe un blocage entre l'utilisateur courant et target_id
CREATE OR REPLACE FUNCTION public.is_blocked_between(p_other_user_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.user_blocks b
        WHERE (b.blocker_id = auth.uid() AND b.blocked_id = p_other_user_id)
           OR (b.blocker_id = p_other_user_id AND b.blocked_id = auth.uid())
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

-- 2. TABLE DES PUBLICATIONS (posts)
CREATE TABLE IF NOT EXISTS public.posts (
    id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    author_id        UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    post_type        TEXT        NOT NULL DEFAULT 'discovery'
                                 CHECK (post_type IN ('discovery', 'question', 'project_showcase', 'discussion')),
    title            TEXT,
    body             TEXT        NOT NULL,
    media_urls       TEXT[]      NOT NULL DEFAULT '{}',
    audience         TEXT        NOT NULL DEFAULT 'public'
                                 CHECK (audience IN ('public', 'friends', 'private', 'group')),
    allow_reshare    BOOLEAN     NOT NULL DEFAULT true,
    linked_course_id UUID        REFERENCES public.teacher_courses(id) ON DELETE SET NULL,
    algo_snippet     TEXT,
    is_deleted       BOOLEAN     NOT NULL DEFAULT false,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    -- Règle stricte : seul un post public peut être repartagé
    CONSTRAINT posts_reshare_only_public CHECK (audience = 'public' OR allow_reshare = false)
);

CREATE INDEX IF NOT EXISTS idx_posts_author_created ON public.posts(author_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_audience_created ON public.posts(audience, created_at DESC) WHERE is_deleted = false;
CREATE INDEX IF NOT EXISTS idx_posts_type ON public.posts(post_type) WHERE is_deleted = false;

DROP TRIGGER IF EXISTS trg_posts_updated_at ON public.posts;
CREATE TRIGGER trg_posts_updated_at
    BEFORE UPDATE ON public.posts
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;

-- Helper centralisé pour savoir si l'utilisateur courant peut voir un post
CREATE OR REPLACE FUNCTION public.can_view_post(p_post_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_author UUID;
    v_audience TEXT;
    v_deleted BOOLEAN;
BEGIN
    SELECT author_id, audience, is_deleted
    INTO v_author, v_audience, v_deleted
    FROM public.posts
    WHERE id = p_post_id;

    IF v_author IS NULL OR v_deleted = true THEN
        RETURN false;
    END IF;

    IF public.is_blocked_between(v_author) THEN
        RETURN false;
    END IF;

    IF v_author = auth.uid() THEN
        RETURN true;
    END IF;

    IF v_audience = 'public' THEN
        RETURN true;
    END IF;

    -- Les audiences 'friends' et 'group' seront ouvertes aux Étapes 4 et 5
    RETURN false;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

DROP POLICY IF EXISTS "Lecture des publications autorisées" ON public.posts;
CREATE POLICY "Lecture des publications autorisées"
    ON public.posts FOR SELECT
    TO anon, authenticated
    USING (
        is_deleted = false
        AND NOT public.is_blocked_between(author_id)
        AND (
            audience = 'public'
            OR (auth.uid() IS NOT NULL AND auth.uid() = author_id)
        )
    );

DROP POLICY IF EXISTS "Créer une publication" ON public.posts;
CREATE POLICY "Créer une publication"
    ON public.posts FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Modifier sa propre publication" ON public.posts;
CREATE POLICY "Modifier sa propre publication"
    ON public.posts FOR UPDATE
    TO authenticated
    USING (auth.uid() = author_id OR public.is_admin())
    WITH CHECK (auth.uid() = author_id OR public.is_admin());

DROP POLICY IF EXISTS "Supprimer sa propre publication" ON public.posts;
CREATE POLICY "Supprimer sa propre publication"
    ON public.posts FOR DELETE
    TO authenticated
    USING (auth.uid() = author_id OR public.is_admin());

-- 3. RÉACTIONS AUX PUBLICATIONS (post_reactions)
CREATE TABLE IF NOT EXISTS public.post_reactions (
    post_id       UUID        NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    user_id       UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    reaction_type TEXT        NOT NULL DEFAULT 'useful'
                              CHECK (reaction_type IN ('useful', 'like', 'bravo')),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (post_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_post_reactions_post ON public.post_reactions(post_id);

ALTER TABLE public.post_reactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture réactions si post visible" ON public.post_reactions;
CREATE POLICY "Lecture réactions si post visible"
    ON public.post_reactions FOR SELECT
    TO authenticated
    USING (public.can_view_post(post_id) AND NOT public.is_blocked_between(user_id));

DROP POLICY IF EXISTS "Réagir à un post visible" ON public.post_reactions;
CREATE POLICY "Réagir à un post visible"
    ON public.post_reactions FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id AND public.can_view_post(post_id));

DROP POLICY IF EXISTS "Modifier sa réaction" ON public.post_reactions;
CREATE POLICY "Modifier sa réaction"
    ON public.post_reactions FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id AND public.can_view_post(post_id))
    WITH CHECK (auth.uid() = user_id AND public.can_view_post(post_id));

DROP POLICY IF EXISTS "Retirer sa réaction" ON public.post_reactions;
CREATE POLICY "Retirer sa réaction"
    ON public.post_reactions FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- 4. COMMENTAIRES (post_comments — 1 niveau de réponse via parent_id)
CREATE TABLE IF NOT EXISTS public.post_comments (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    post_id    UUID        NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    author_id  UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    parent_id  UUID        REFERENCES public.post_comments(id) ON DELETE CASCADE,
    body       TEXT        NOT NULL,
    is_deleted BOOLEAN     NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_post_comments_post ON public.post_comments(post_id, created_at ASC);

DROP TRIGGER IF EXISTS trg_post_comments_updated_at ON public.post_comments;
CREATE TRIGGER trg_post_comments_updated_at
    BEFORE UPDATE ON public.post_comments
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.post_comments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture commentaires si post visible" ON public.post_comments;
CREATE POLICY "Lecture commentaires si post visible"
    ON public.post_comments FOR SELECT
    TO authenticated
    USING (
        is_deleted = false
        AND public.can_view_post(post_id)
        AND NOT public.is_blocked_between(author_id)
    );

DROP POLICY IF EXISTS "Commenter un post visible" ON public.post_comments;
CREATE POLICY "Commenter un post visible"
    ON public.post_comments FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = author_id AND public.can_view_post(post_id));

DROP POLICY IF EXISTS "Supprimer ou modifier son commentaire" ON public.post_comments;
CREATE POLICY "Supprimer ou modifier son commentaire"
    ON public.post_comments FOR UPDATE
    TO authenticated
    USING (auth.uid() = author_id OR public.is_admin())
    WITH CHECK (auth.uid() = author_id OR public.is_admin());

DROP POLICY IF EXISTS "Effacer son commentaire" ON public.post_comments;
CREATE POLICY "Effacer son commentaire"
    ON public.post_comments FOR DELETE
    TO authenticated
    USING (auth.uid() = author_id OR public.is_admin());

-- 5. ENREGISTREMENTS PERSONNELS (saved_posts)
CREATE TABLE IF NOT EXISTS public.saved_posts (
    user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    post_id    UUID        NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (user_id, post_id)
);

CREATE INDEX IF NOT EXISTS idx_saved_posts_user ON public.saved_posts(user_id, created_at DESC);

ALTER TABLE public.saved_posts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Gérer ses propres enregistrements" ON public.saved_posts;
CREATE POLICY "Gérer ses propres enregistrements"
    ON public.saved_posts FOR ALL
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id AND public.can_view_post(post_id));

-- 6. SIGNALEMENTS (content_reports)
CREATE TABLE IF NOT EXISTS public.content_reports (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    reporter_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    target_type TEXT        NOT NULL CHECK (target_type IN ('post', 'comment', 'user')),
    target_id   UUID        NOT NULL,
    reason      TEXT        NOT NULL,
    details     TEXT,
    status      TEXT        NOT NULL DEFAULT 'pending'
                            CHECK (status IN ('pending', 'reviewed', 'dismissed')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_content_reports_status ON public.content_reports(status, created_at DESC);

ALTER TABLE public.content_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Créer un signalement" ON public.content_reports;
CREATE POLICY "Créer un signalement"
    ON public.content_reports FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = reporter_id);

DROP POLICY IF EXISTS "Voir ses signalements ou admin" ON public.content_reports;
CREATE POLICY "Voir ses signalements ou admin"
    ON public.content_reports FOR SELECT
    TO authenticated
    USING (auth.uid() = reporter_id OR public.is_admin());

DROP POLICY IF EXISTS "Admin traite les signalements" ON public.content_reports;
CREATE POLICY "Admin traite les signalements"
    ON public.content_reports FOR UPDATE
    TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

-- 7. BUCKET STORAGE 'post-media' (public en lecture, max 5 Mo, images uniquement)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'post-media',
    'post-media',
    true,
    5242880,
    ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

DROP POLICY IF EXISTS "Lecture publique post-media" ON storage.objects;
CREATE POLICY "Lecture publique post-media"
    ON storage.objects FOR SELECT
    TO anon, authenticated
    USING (bucket_id = 'post-media');

DROP POLICY IF EXISTS "Auteur dépose média de post" ON storage.objects;
CREATE POLICY "Auteur dépose média de post"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'post-media'
        AND auth.uid()::text = (storage.foldername(name))[1]
    );

DROP POLICY IF EXISTS "Auteur supprime média de post" ON storage.objects;
CREATE POLICY "Auteur supprime média de post"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'post-media'
        AND (auth.uid()::text = (storage.foldername(name))[1] OR public.is_admin())
    );
