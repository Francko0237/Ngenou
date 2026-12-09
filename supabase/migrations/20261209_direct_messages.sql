-- ==============================================================================
-- MESSAGERIE DIRECTE (1-À-1) ENTRE UTILISATEURS & INVITATIONS AUTOMATIQUES
-- Date: 2026-12-09
-- ==============================================================================

CREATE TABLE IF NOT EXISTS public.direct_messages (
    id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    sender_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    recipient_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    body         TEXT        NOT NULL,
    is_read      BOOLEAN     NOT NULL DEFAULT false,
    is_deleted   BOOLEAN     NOT NULL DEFAULT false,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT dm_no_self CHECK (sender_id <> recipient_id)
);

CREATE INDEX IF NOT EXISTS idx_direct_messages_pair_created
    ON public.direct_messages (
        LEAST(sender_id, recipient_id),
        GREATEST(sender_id, recipient_id),
        created_at ASC
    );

CREATE INDEX IF NOT EXISTS idx_direct_messages_recipient_unread
    ON public.direct_messages (recipient_id, is_read)
    WHERE is_deleted = false;

ALTER TABLE public.direct_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lire ses propres messages directs" ON public.direct_messages;
CREATE POLICY "Lire ses propres messages directs"
    ON public.direct_messages FOR SELECT
    TO authenticated
    USING (
        is_deleted = false
        AND (auth.uid() = sender_id OR auth.uid() = recipient_id)
    );

DROP POLICY IF EXISTS "Envoyer un message direct" ON public.direct_messages;
CREATE POLICY "Envoyer un message direct"
    ON public.direct_messages FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = sender_id
        AND sender_id <> recipient_id
        AND NOT public.is_blocked_between(recipient_id)
    );

DROP POLICY IF EXISTS "Mettre à jour un message direct" ON public.direct_messages;
CREATE POLICY "Mettre à jour un message direct"
    ON public.direct_messages FOR UPDATE
    TO authenticated
    USING (auth.uid() = recipient_id OR auth.uid() = sender_id)
    WITH CHECK (auth.uid() = recipient_id OR auth.uid() = sender_id);

-- Activer Realtime sur direct_messages
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.direct_messages;
    END IF;
EXCEPTION WHEN duplicate_object THEN
    NULL;
END $$;

-- Autoriser le type 'direct_message' dans notifications si souhaité
ALTER TABLE public.notifications
    DROP CONSTRAINT IF EXISTS notifications_type_check;
ALTER TABLE public.notifications
    ADD CONSTRAINT notifications_type_check CHECK (
        type IN (
            'friend_request',
            'friend_accepted',
            'post_comment',
            'post_reaction',
            'new_course',
            'teacher_approved',
            'direct_message'
        )
    );
