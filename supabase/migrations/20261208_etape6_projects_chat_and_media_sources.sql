-- ==============================================================================
-- ÉTAPE 6 : TCHAT DE GROUPE, MODULES PROJETS & SOCLE SOURCES MÉDIAS
-- Date: 2026-12-08
-- ==============================================================================

-- 1. MESSAGERIE DE GROUPE (group_messages)
CREATE TABLE IF NOT EXISTS public.group_messages (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id    UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    sender_id   UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    body        TEXT        NOT NULL,
    reply_to_id UUID        REFERENCES public.group_messages(id) ON DELETE SET NULL,
    is_deleted  BOOLEAN     NOT NULL DEFAULT false,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_group_messages_group_created
    ON public.group_messages(group_id, created_at ASC);

ALTER TABLE public.group_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Membres actifs lisent le tchat du groupe" ON public.group_messages;
CREATE POLICY "Membres actifs lisent le tchat du groupe"
    ON public.group_messages FOR SELECT
    TO authenticated
    USING (
        is_deleted = false
        AND public.is_group_active_member(group_id, auth.uid())
    );

DROP POLICY IF EXISTS "Membres non mutés envoient des messages" ON public.group_messages;
CREATE POLICY "Membres non mutés envoient des messages"
    ON public.group_messages FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = sender_id
        AND public.can_post_in_group(group_id, auth.uid())
    );

DROP POLICY IF EXISTS "Auteur ou modérateur masque un message" ON public.group_messages;
CREATE POLICY "Auteur ou modérateur masque un message"
    ON public.group_messages FOR UPDATE
    TO authenticated
    USING (
        auth.uid() = sender_id
        OR public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

-- Activer Realtime sur group_messages si la publication existe
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.group_messages;
    END IF;
EXCEPTION WHEN duplicate_object THEN
    NULL;
END $$;

-- 2. TÂCHES COLLABORATIVES DES GROUPES DE PROJETS (group_tasks)
CREATE TABLE IF NOT EXISTS public.group_tasks (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id    UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    title       TEXT        NOT NULL,
    description TEXT        NOT NULL DEFAULT '',
    assigned_to UUID        REFERENCES auth.users(id) ON DELETE SET NULL,
    status      TEXT        NOT NULL DEFAULT 'todo'
                            CHECK (status IN ('todo', 'in_progress', 'done')),
    due_date    TIMESTAMPTZ,
    created_by  UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_group_tasks_group ON public.group_tasks(group_id, status, created_at DESC);

DROP TRIGGER IF EXISTS trg_group_tasks_updated_at ON public.group_tasks;
CREATE TRIGGER trg_group_tasks_updated_at
    BEFORE UPDATE ON public.group_tasks
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.group_tasks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Membres lisent les tâches du projet" ON public.group_tasks;
CREATE POLICY "Membres lisent les tâches du projet"
    ON public.group_tasks FOR SELECT
    TO authenticated
    USING (public.is_group_active_member(group_id, auth.uid()));

DROP POLICY IF EXISTS "Membres créent des tâches" ON public.group_tasks;
CREATE POLICY "Membres créent des tâches"
    ON public.group_tasks FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = created_by
        AND public.can_post_in_group(group_id, auth.uid())
    );

DROP POLICY IF EXISTS "Membres mettent à jour les tâches" ON public.group_tasks;
CREATE POLICY "Membres mettent à jour les tâches"
    ON public.group_tasks FOR UPDATE
    TO authenticated
    USING (public.is_group_active_member(group_id, auth.uid()))
    WITH CHECK (public.is_group_active_member(group_id, auth.uid()));

DROP POLICY IF EXISTS "Créateur ou modérateur supprime une tâche" ON public.group_tasks;
CREATE POLICY "Créateur ou modérateur supprime une tâche"
    ON public.group_tasks FOR DELETE
    TO authenticated
    USING (
        auth.uid() = created_by
        OR public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

-- 3. RESSOURCES & FICHIERS PARTAGÉS DE GROUPE (group_resources + bucket privé)
CREATE TABLE IF NOT EXISTS public.group_resources (
    id            UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id      UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    uploader_id   UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title         TEXT        NOT NULL,
    resource_type TEXT        NOT NULL DEFAULT 'file'
                              CHECK (resource_type IN ('file', 'link', 'course', 'algo')),
    file_path     TEXT,
    external_url  TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_group_resources_group ON public.group_resources(group_id, created_at DESC);

ALTER TABLE public.group_resources ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Membres lisent les ressources du groupe" ON public.group_resources;
CREATE POLICY "Membres lisent les ressources du groupe"
    ON public.group_resources FOR SELECT
    TO authenticated
    USING (public.is_group_active_member(group_id, auth.uid()));

DROP POLICY IF EXISTS "Membres ajoutent des ressources" ON public.group_resources;
CREATE POLICY "Membres ajoutent des ressources"
    ON public.group_resources FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = uploader_id
        AND public.can_post_in_group(group_id, auth.uid())
    );

DROP POLICY IF EXISTS "Auteur ou modérateur supprime une ressource" ON public.group_resources;
CREATE POLICY "Auteur ou modérateur supprime une ressource"
    ON public.group_resources FOR DELETE
    TO authenticated
    USING (
        auth.uid() = uploader_id
        OR public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

-- Bucket privé 'group-resources' (max 10 Mo) : accès réservé aux membres du groupe <group_id>/...
INSERT INTO storage.buckets (id, name, public, file_size_limit)
VALUES ('group-resources', 'group-resources', false, 10485760)
ON CONFLICT (id) DO UPDATE SET
    public = false,
    file_size_limit = 10485760;

DROP POLICY IF EXISTS "Membres lisent fichiers privés du groupe" ON storage.objects;
CREATE POLICY "Membres lisent fichiers privés du groupe"
    ON storage.objects FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'group-resources'
        AND public.is_group_active_member(((storage.foldername(name))[1])::uuid, auth.uid())
    );

DROP POLICY IF EXISTS "Membres déposent fichiers dans le groupe" ON storage.objects;
CREATE POLICY "Membres déposent fichiers dans le groupe"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'group-resources'
        AND public.can_post_in_group(((storage.foldername(name))[1])::uuid, auth.uid())
    );

DROP POLICY IF EXISTS "Membres ou modérateurs suppriment fichiers du groupe" ON storage.objects;
CREATE POLICY "Membres ou modérateurs suppriment fichiers du groupe"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'group-resources'
        AND public.has_group_role(((storage.foldername(name))[1])::uuid, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

-- 4. SOCLE SOURCES MÉDIAS OFFICIELS (lecture seule côté auteur externe)
CREATE TABLE IF NOT EXISTS public.media_sources (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    slug              TEXT        NOT NULL UNIQUE,
    name              TEXT        NOT NULL,
    description       TEXT        NOT NULL DEFAULT '',
    logo_url          TEXT,
    domain_tags       TEXT[]      NOT NULL DEFAULT '{}',
    api_type          TEXT        NOT NULL DEFAULT 'partner'
                                  CHECK (api_type IN ('rss', 'api', 'partner', 'internal_curation')),
    attribution_rules TEXT        NOT NULL DEFAULT 'Extrait court + lien vers la source originale',
    is_active         BOOLEAN     NOT NULL DEFAULT false,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE TABLE IF NOT EXISTS public.media_articles (
    id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id    UUID        NOT NULL REFERENCES public.media_sources(id) ON DELETE CASCADE,
    title        TEXT        NOT NULL,
    excerpt      TEXT        NOT NULL DEFAULT '',
    external_url TEXT        NOT NULL,
    domain_tag   TEXT        NOT NULL DEFAULT 'Tech & Sciences',
    published_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE TABLE IF NOT EXISTS public.media_article_comments (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    article_id UUID        NOT NULL REFERENCES public.media_articles(id) ON DELETE CASCADE,
    author_id  UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    body       TEXT        NOT NULL,
    is_deleted BOOLEAN     NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

ALTER TABLE public.media_sources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_articles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_article_comments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture sources médias actives ou admin" ON public.media_sources;
CREATE POLICY "Lecture sources médias actives ou admin"
    ON public.media_sources FOR SELECT
    TO anon, authenticated
    USING (is_active = true OR public.is_admin());

DROP POLICY IF EXISTS "Admin gère les sources médias" ON public.media_sources;
CREATE POLICY "Admin gère les sources médias"
    ON public.media_sources FOR ALL
    TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "Lecture articles de sources actives ou admin" ON public.media_articles;
CREATE POLICY "Lecture articles de sources actives ou admin"
    ON public.media_articles FOR SELECT
    TO anon, authenticated
    USING (
        public.is_admin()
        OR EXISTS (
            SELECT 1 FROM public.media_sources ms
            WHERE ms.id = source_id AND ms.is_active = true
        )
    );

DROP POLICY IF EXISTS "Admin publie les articles médias" ON public.media_articles;
CREATE POLICY "Admin publie les articles médias"
    ON public.media_articles FOR ALL
    TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "Lecture commentaires d'articles" ON public.media_article_comments;
CREATE POLICY "Lecture commentaires d'articles"
    ON public.media_article_comments FOR SELECT
    TO authenticated
    USING (is_deleted = false AND NOT public.is_blocked_between(author_id));

DROP POLICY IF EXISTS "Commenter un article média" ON public.media_article_comments;
CREATE POLICY "Commenter un article média"
    ON public.media_article_comments FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Supprimer son commentaire média" ON public.media_article_comments;
CREATE POLICY "Supprimer son commentaire média"
    ON public.media_article_comments FOR UPDATE
    TO authenticated
    USING (auth.uid() = author_id OR public.is_admin());
