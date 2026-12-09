-- ==============================================================================
-- TCHAT RICHE (GROUPES & MESSAGES DIRECTS) :
-- Vocaux, Images, Documents, Audio, Réponses, Réactions Emoji & Accusés de lecture
-- Date: 2026-12-09
-- ==============================================================================

-- 1. BUCKET STORAGE POUR MÉDIAS DE TCHAT (images, documents, audio, vocaux)
INSERT INTO storage.buckets (id, name, public)
VALUES ('chat_media', 'chat_media', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "Lecture publique chat_media" ON storage.objects;
CREATE POLICY "Lecture publique chat_media"
    ON storage.objects FOR SELECT
    TO public
    USING (bucket_id = 'chat_media');

DROP POLICY IF EXISTS "Upload authentifié chat_media" ON storage.objects;
CREATE POLICY "Upload authentifié chat_media"
    ON storage.objects FOR INSERT
    TO authenticated
    WITH CHECK (bucket_id = 'chat_media');

DROP POLICY IF EXISTS "Suppression propre chat_media" ON storage.objects;
CREATE POLICY "Suppression propre chat_media"
    ON storage.objects FOR DELETE
    TO authenticated
    USING (bucket_id = 'chat_media' AND owner = auth.uid());

-- 2. EXTENSION DE direct_messages
ALTER TABLE public.direct_messages
    ADD COLUMN IF NOT EXISTS reply_to_id UUID REFERENCES public.direct_messages(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS message_type TEXT NOT NULL DEFAULT 'text'
        CHECK (message_type IN ('text', 'image', 'document', 'audio', 'voice')),
    ADD COLUMN IF NOT EXISTS media_url TEXT,
    ADD COLUMN IF NOT EXISTS media_name TEXT,
    ADD COLUMN IF NOT EXISTS media_duration_ms INTEGER,
    ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()),
    ADD COLUMN IF NOT EXISTS read_at TIMESTAMPTZ;

-- 3. RÉACTIONS SUR direct_messages
CREATE TABLE IF NOT EXISTS public.direct_message_reactions (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id UUID        NOT NULL REFERENCES public.direct_messages(id) ON DELETE CASCADE,
    user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    emoji      TEXT        NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE (message_id, user_id, emoji)
);

ALTER TABLE public.direct_message_reactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lire réactions messages directs" ON public.direct_message_reactions;
CREATE POLICY "Lire réactions messages directs"
    ON public.direct_message_reactions FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.direct_messages dm
            WHERE dm.id = message_id
              AND (dm.sender_id = auth.uid() OR dm.recipient_id = auth.uid())
        )
    );

DROP POLICY IF EXISTS "Ajouter réaction message direct" ON public.direct_message_reactions;
CREATE POLICY "Ajouter réaction message direct"
    ON public.direct_message_reactions FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.direct_messages dm
            WHERE dm.id = message_id
              AND (dm.sender_id = auth.uid() OR dm.recipient_id = auth.uid())
        )
    );

DROP POLICY IF EXISTS "Supprimer sa réaction message direct" ON public.direct_message_reactions;
CREATE POLICY "Supprimer sa réaction message direct"
    ON public.direct_message_reactions FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- 4. EXTENSION DE group_messages
ALTER TABLE public.group_messages
    ADD COLUMN IF NOT EXISTS message_type TEXT NOT NULL DEFAULT 'text'
        CHECK (message_type IN ('text', 'image', 'document', 'audio', 'voice')),
    ADD COLUMN IF NOT EXISTS media_url TEXT,
    ADD COLUMN IF NOT EXISTS media_name TEXT,
    ADD COLUMN IF NOT EXISTS media_duration_ms INTEGER,
    ADD COLUMN IF NOT EXISTS read_by UUID[] NOT NULL DEFAULT '{}'::uuid[];

-- 5. RÉACTIONS SUR group_messages
CREATE TABLE IF NOT EXISTS public.group_message_reactions (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id UUID        NOT NULL REFERENCES public.group_messages(id) ON DELETE CASCADE,
    user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    emoji      TEXT        NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE (message_id, user_id, emoji)
);

ALTER TABLE public.group_message_reactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Membres lisent réactions groupe" ON public.group_message_reactions;
CREATE POLICY "Membres lisent réactions groupe"
    ON public.group_message_reactions FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.group_messages gm
            WHERE gm.id = message_id
              AND public.is_group_active_member(gm.group_id, auth.uid())
        )
    );

DROP POLICY IF EXISTS "Membres ajoutent réaction groupe" ON public.group_message_reactions;
CREATE POLICY "Membres ajoutent réaction groupe"
    ON public.group_message_reactions FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.group_messages gm
            WHERE gm.id = message_id
              AND public.is_group_active_member(gm.group_id, auth.uid())
        )
    );

DROP POLICY IF EXISTS "Supprimer sa réaction groupe" ON public.group_message_reactions;
CREATE POLICY "Supprimer sa réaction groupe"
    ON public.group_message_reactions FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- 6. RPC POUR MARQUER LES MESSAGES DE GROUPE COMME LUS
CREATE OR REPLACE FUNCTION public.mark_group_messages_read(p_group_id UUID)
RETURNS VOID AS $$
BEGIN
    UPDATE public.group_messages
    SET read_by = array_append(read_by, auth.uid())
    WHERE group_id = p_group_id
      AND is_deleted = false
      AND sender_id <> auth.uid()
      AND NOT (read_by @> ARRAY[auth.uid()]);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- 7. REALTIME SUR RÉACTIONS
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.direct_message_reactions;
        ALTER PUBLICATION supabase_realtime ADD TABLE public.group_message_reactions;
    END IF;
EXCEPTION WHEN duplicate_object THEN
    NULL;
END $$;
