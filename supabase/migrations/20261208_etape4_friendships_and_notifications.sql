-- ==============================================================================
-- ÉTAPE 4 : AMITIÉS SYMÉTRIQUES, AUDIENCE 'AMIS' & NOTIFICATIONS SOCIALES
-- Date: 2026-12-08
-- ==============================================================================

-- 1. TABLE DES AMITIÉS SYMÉTRIQUES (friendships)
CREATE TABLE IF NOT EXISTS public.friendships (
    id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    addressee_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    status       TEXT        NOT NULL DEFAULT 'pending'
                             CHECK (status IN ('pending', 'accepted', 'declined')),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT friendships_no_self CHECK (requester_id <> addressee_id)
);

-- Unicité normalisée : une seule relation par paire (A, B) quel que soit l'ordre
CREATE UNIQUE INDEX IF NOT EXISTS uq_friendships_pair
    ON public.friendships (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id));

CREATE INDEX IF NOT EXISTS idx_friendships_requester ON public.friendships(requester_id, status);
CREATE INDEX IF NOT EXISTS idx_friendships_addressee ON public.friendships(addressee_id, status);

DROP TRIGGER IF EXISTS trg_friendships_updated_at ON public.friendships;
CREATE TRIGGER trg_friendships_updated_at
    BEFORE UPDATE ON public.friendships
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Voir ses propres relations d'amitié" ON public.friendships;
CREATE POLICY "Voir ses propres relations d'amitié"
    ON public.friendships FOR SELECT
    TO authenticated
    USING (auth.uid() = requester_id OR auth.uid() = addressee_id);

DROP POLICY IF EXISTS "Envoyer une demande d'amitié" ON public.friendships;
CREATE POLICY "Envoyer une demande d'amitié"
    ON public.friendships FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = requester_id
        AND requester_id <> addressee_id
        AND status = 'pending'
        AND NOT public.is_blocked_between(addressee_id)
    );

DROP POLICY IF EXISTS "Répondre à une demande d'amitié" ON public.friendships;
CREATE POLICY "Répondre à une demande d'amitié"
    ON public.friendships FOR UPDATE
    TO authenticated
    USING (auth.uid() = addressee_id OR auth.uid() = requester_id)
    WITH CHECK (
        (auth.uid() = addressee_id AND status IN ('accepted', 'declined'))
        OR (auth.uid() = requester_id AND status = 'pending')
    );

DROP POLICY IF EXISTS "Retirer ou annuler une amitié" ON public.friendships;
CREATE POLICY "Retirer ou annuler une amitié"
    ON public.friendships FOR DELETE
    TO authenticated
    USING (auth.uid() = requester_id OR auth.uid() = addressee_id);

-- 2. HELPER SQL PERFORMANT POUR VÉRIFIER L'AMITIÉ
CREATE OR REPLACE FUNCTION public.are_friends(p_user_a UUID, p_user_b UUID)
RETURNS BOOLEAN AS $$
BEGIN
    IF p_user_a IS NULL OR p_user_b IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.friendships f
        WHERE LEAST(f.requester_id, f.addressee_id) = LEAST(p_user_a, p_user_b)
          AND GREATEST(f.requester_id, f.addressee_id) = GREATEST(p_user_a, p_user_b)
          AND f.status = 'accepted'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

-- 3. MISE À JOUR DE can_view_post() ET DES POLICIES DE posts POUR L'AUDIENCE 'friends'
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

    IF v_audience = 'friends' AND auth.uid() IS NOT NULL THEN
        RETURN public.are_friends(auth.uid(), v_author);
    END IF;

    -- L'audience 'group' sera ouverte à l'Étape 5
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
            OR (auth.uid() IS NOT NULL AND audience = 'friends' AND public.are_friends(auth.uid(), author_id))
        )
    );

-- 4. TABLE DES NOTIFICATIONS SOCIALES (notifications)
CREATE TABLE IF NOT EXISTS public.notifications (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    actor_id   UUID        REFERENCES auth.users(id) ON DELETE SET NULL,
    type       TEXT        NOT NULL CHECK (
                             type IN (
                               'friend_request',
                               'friend_accepted',
                               'post_comment',
                               'post_reaction',
                               'new_course',
                               'teacher_approved'
                             )
                           ),
    title      TEXT        NOT NULL,
    body       TEXT        NOT NULL DEFAULT '',
    target_id  UUID,
    is_read    BOOLEAN     NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
    ON public.notifications(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
    ON public.notifications(user_id)
    WHERE is_read = false;

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Voir ses propres notifications" ON public.notifications;
CREATE POLICY "Voir ses propres notifications"
    ON public.notifications FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Marquer ses notifications comme lues" ON public.notifications;
CREATE POLICY "Marquer ses notifications comme lues"
    ON public.notifications FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Supprimer ses propres notifications" ON public.notifications;
CREATE POLICY "Supprimer ses propres notifications"
    ON public.notifications FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- 5. TRIGGERS SERVEUR POUR GÉNÉRER LES NOTIFICATIONS SANS SPAM
CREATE OR REPLACE FUNCTION public.notify_on_friendship()
RETURNS TRIGGER AS $$
DECLARE
    v_actor_name TEXT;
BEGIN
    IF TG_OP = 'INSERT' AND NEW.status = 'pending' THEN
        SELECT COALESCE(username, 'Un apprenant') INTO v_actor_name
        FROM public.profiles WHERE id = NEW.requester_id;

        INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
        VALUES (
            NEW.addressee_id,
            NEW.requester_id,
            'friend_request',
            'Nouvelle demande d''amitié',
            v_actor_name || ' souhaite devenir ton ami(e).',
            NEW.requester_id
        );
    ELSIF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status = 'accepted' THEN
        SELECT COALESCE(username, 'Un apprenant') INTO v_actor_name
        FROM public.profiles WHERE id = NEW.addressee_id;

        INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
        VALUES (
            NEW.requester_id,
            NEW.addressee_id,
            'friend_accepted',
            'Demande d''amitié acceptée',
            v_actor_name || ' a accepté ta demande d''amitié.',
            NEW.addressee_id
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trg_notify_friendship ON public.friendships;
CREATE TRIGGER trg_notify_friendship
    AFTER INSERT OR UPDATE ON public.friendships
    FOR EACH ROW
    EXECUTE FUNCTION public.notify_on_friendship();

CREATE OR REPLACE FUNCTION public.notify_on_post_comment()
RETURNS TRIGGER AS $$
DECLARE
    v_post_author UUID;
    v_actor_name TEXT;
BEGIN
    SELECT author_id INTO v_post_author FROM public.posts WHERE id = NEW.post_id;
    IF v_post_author IS NOT NULL AND v_post_author <> NEW.author_id THEN
        SELECT COALESCE(username, 'Un membre') INTO v_actor_name
        FROM public.profiles WHERE id = NEW.author_id;

        INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
        VALUES (
            v_post_author,
            NEW.author_id,
            'post_comment',
            'Nouveau commentaire',
            v_actor_name || ' a commenté ta publication.',
            NEW.post_id
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trg_notify_post_comment ON public.post_comments;
CREATE TRIGGER trg_notify_post_comment
    AFTER INSERT ON public.post_comments
    FOR EACH ROW
    EXECUTE FUNCTION public.notify_on_post_comment();

CREATE OR REPLACE FUNCTION public.notify_on_post_reaction()
RETURNS TRIGGER AS $$
DECLARE
    v_post_author UUID;
    v_actor_name TEXT;
BEGIN
    SELECT author_id INTO v_post_author FROM public.posts WHERE id = NEW.post_id;
    IF v_post_author IS NOT NULL AND v_post_author <> NEW.user_id THEN
        SELECT COALESCE(username, 'Un membre') INTO v_actor_name
        FROM public.profiles WHERE id = NEW.user_id;

        INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
        VALUES (
            v_post_author,
            NEW.user_id,
            'post_reaction',
            'Publication jugée utile',
            v_actor_name || ' a trouvé ta publication utile.',
            NEW.post_id
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trg_notify_post_reaction ON public.post_reactions;
CREATE TRIGGER trg_notify_post_reaction
    AFTER INSERT ON public.post_reactions
    FOR EACH ROW
    EXECUTE FUNCTION public.notify_on_post_reaction();
