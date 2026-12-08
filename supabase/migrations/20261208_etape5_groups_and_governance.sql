-- ==============================================================================
-- ÉTAPE 5 : GROUPES COMMUNAUTAIRES (PUBLIC / PRIVÉ) & GOUVERNANCE DURABLE
-- Date: 2026-12-08
-- ==============================================================================

-- 1. TABLE DES GROUPES (groups)
CREATE TABLE IF NOT EXISTS public.groups (
    id                    UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    name                  TEXT        NOT NULL,
    description           TEXT        NOT NULL DEFAULT '',
    category              TEXT        NOT NULL DEFAULT 'community'
                                      CHECK (category IN ('community', 'project')),
    visibility            TEXT        NOT NULL DEFAULT 'public'
                                      CHECK (visibility IN ('public', 'private')),
    join_policy           TEXT        NOT NULL DEFAULT 'open'
                                      CHECK (join_policy IN ('open', 'approval', 'invite_only')),
    owner_id              UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    owner_last_active_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    rules                 TEXT        NOT NULL DEFAULT '',
    cover_url             TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_groups_visibility ON public.groups(visibility, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_groups_owner ON public.groups(owner_id);

DROP TRIGGER IF EXISTS trg_groups_updated_at ON public.groups;
CREATE TRIGGER trg_groups_updated_at
    BEFORE UPDATE ON public.groups
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

-- 2. TABLE DES MEMBRES DE GROUPE (group_members)
CREATE TABLE IF NOT EXISTS public.group_members (
    group_id    UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    user_id     UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role        TEXT        NOT NULL DEFAULT 'member'
                            CHECK (role IN ('owner', 'admin', 'moderator', 'member')),
    status      TEXT        NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'muted', 'banned')),
    muted_until TIMESTAMPTZ,
    joined_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (group_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_group_members_user ON public.group_members(user_id, status);
CREATE INDEX IF NOT EXISTS idx_group_members_group ON public.group_members(group_id, role);

-- 3. INVITATIONS & DEMANDES D'ADHÉSION
CREATE TABLE IF NOT EXISTS public.group_invitations (
    id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id   UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    inviter_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    invitee_id UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    status     TEXT        NOT NULL DEFAULT 'pending'
                           CHECK (status IN ('pending', 'accepted', 'declined')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT group_invitations_no_self CHECK (inviter_id <> invitee_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_group_invitations_pending
    ON public.group_invitations(group_id, invitee_id)
    WHERE status = 'pending';

CREATE TABLE IF NOT EXISTS public.group_join_requests (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id    UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    user_id     UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    message     TEXT        NOT NULL DEFAULT '',
    status      TEXT        NOT NULL DEFAULT 'pending'
                            CHECK (status IN ('pending', 'approved', 'rejected')),
    reviewed_by UUID        REFERENCES auth.users(id),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_group_join_requests_pending
    ON public.group_join_requests(group_id, user_id)
    WHERE status = 'pending';

-- 4. JOURNAL D'AUDIT & MODÉRATION (group_audit_logs)
CREATE TABLE IF NOT EXISTS public.group_audit_logs (
    id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    group_id       UUID        NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
    actor_id       UUID        REFERENCES auth.users(id) ON DELETE SET NULL,
    action         TEXT        NOT NULL,
    target_user_id UUID        REFERENCES auth.users(id) ON DELETE SET NULL,
    details        TEXT        NOT NULL DEFAULT '',
    created_at     TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_group_audit_logs_group ON public.group_audit_logs(group_id, created_at DESC);

-- 5. LIER posts AUX GROUPES (group_id)
ALTER TABLE public.posts
    ADD COLUMN IF NOT EXISTS group_id UUID REFERENCES public.groups(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_posts_group ON public.posts(group_id, created_at DESC)
    WHERE is_deleted = false AND group_id IS NOT NULL;

-- 6. HELPERS RLS ANTI-RÉCURSION
CREATE OR REPLACE FUNCTION public.is_group_active_member(p_group_id UUID, p_user_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
    IF p_group_id IS NULL OR p_user_id IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.group_members gm
        WHERE gm.group_id = p_group_id
          AND gm.user_id = p_user_id
          AND gm.status IN ('active', 'muted')
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

CREATE OR REPLACE FUNCTION public.can_post_in_group(p_group_id UUID, p_user_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
    IF p_group_id IS NULL OR p_user_id IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.group_members gm
        WHERE gm.group_id = p_group_id
          AND gm.user_id = p_user_id
          AND (
              gm.status = 'active'
              OR (gm.status = 'muted' AND gm.muted_until IS NOT NULL AND gm.muted_until < timezone('utc'::text, now()))
          )
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

CREATE OR REPLACE FUNCTION public.has_group_role(p_group_id UUID, p_user_id UUID, p_roles TEXT[])
RETURNS BOOLEAN AS $$
BEGIN
    IF p_group_id IS NULL OR p_user_id IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.group_members gm
        WHERE gm.group_id = p_group_id
          AND gm.user_id = p_user_id
          AND gm.status = 'active'
          AND gm.role = ANY(p_roles)
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

-- 7. ACTIVER RLS SUR LES TABLES DE GROUPE
ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_join_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_audit_logs ENABLE ROW LEVEL SECURITY;

-- groups
DROP POLICY IF EXISTS "Groupes visibles si public ou membre actif" ON public.groups;
CREATE POLICY "Groupes visibles si public ou membre actif"
    ON public.groups FOR SELECT
    TO authenticated
    USING (
        visibility = 'public'
        OR public.is_group_active_member(id, auth.uid())
    );

DROP POLICY IF EXISTS "Créer un groupe" ON public.groups;
CREATE POLICY "Créer un groupe"
    ON public.groups FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = owner_id);

DROP POLICY IF EXISTS "Modifier un groupe (Chef ou Admin)" ON public.groups;
CREATE POLICY "Modifier un groupe (Chef ou Admin)"
    ON public.groups FOR UPDATE
    TO authenticated
    USING (public.has_group_role(id, auth.uid(), ARRAY['owner', 'admin']))
    WITH CHECK (public.has_group_role(id, auth.uid(), ARRAY['owner', 'admin']));

-- group_members
DROP POLICY IF EXISTS "Voir membres d'un groupe visible" ON public.group_members;
CREATE POLICY "Voir membres d'un groupe visible"
    ON public.group_members FOR SELECT
    TO authenticated
    USING (
        public.is_group_active_member(group_id, auth.uid())
        OR EXISTS (
            SELECT 1 FROM public.groups g
            WHERE g.id = group_id AND g.visibility = 'public'
        )
    );

DROP POLICY IF EXISTS "Rejoindre un groupe public ouvert" ON public.group_members;
CREATE POLICY "Rejoindre un groupe public ouvert"
    ON public.group_members FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = user_id
        AND role = 'member'
        AND status = 'active'
        AND EXISTS (
            SELECT 1 FROM public.groups g
            WHERE g.id = group_id AND g.visibility = 'public' AND g.join_policy = 'open'
        )
    );

DROP POLICY IF EXISTS "Quitter un groupe (sauf chef unique)" ON public.group_members;
CREATE POLICY "Quitter un groupe (sauf chef unique)"
    ON public.group_members FOR DELETE
    TO authenticated
    USING (
        auth.uid() = user_id AND role <> 'owner'
    );

-- group_invitations
DROP POLICY IF EXISTS "Voir ses invitations de groupe" ON public.group_invitations;
CREATE POLICY "Voir ses invitations de groupe"
    ON public.group_invitations FOR SELECT
    TO authenticated
    USING (
        auth.uid() = invitee_id
        OR auth.uid() = inviter_id
        OR public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

DROP POLICY IF EXISTS "Inviter un utilisateur dans un groupe" ON public.group_invitations;
CREATE POLICY "Inviter un utilisateur dans un groupe"
    ON public.group_invitations FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = inviter_id
        AND public.is_group_active_member(group_id, auth.uid())
        AND NOT public.is_blocked_between(invitee_id)
    );

DROP POLICY IF EXISTS "Répondre à une invitation" ON public.group_invitations;
CREATE POLICY "Répondre à une invitation"
    ON public.group_invitations FOR UPDATE
    TO authenticated
    USING (auth.uid() = invitee_id)
    WITH CHECK (auth.uid() = invitee_id AND status IN ('accepted', 'declined'));

-- group_join_requests
DROP POLICY IF EXISTS "Voir demandes d'adhésion" ON public.group_join_requests;
CREATE POLICY "Voir demandes d'adhésion"
    ON public.group_join_requests FOR SELECT
    TO authenticated
    USING (
        auth.uid() = user_id
        OR public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator'])
    );

DROP POLICY IF EXISTS "Demander à rejoindre un groupe" ON public.group_join_requests;
CREATE POLICY "Demander à rejoindre un groupe"
    ON public.group_join_requests FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id AND status = 'pending');

-- group_audit_logs (lecture par l'équipe de gouvernance du groupe)
DROP POLICY IF EXISTS "Lire le journal de modération du groupe" ON public.group_audit_logs;
CREATE POLICY "Lire le journal de modération du groupe"
    ON public.group_audit_logs FOR SELECT
    TO authenticated
    USING (public.has_group_role(group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator']));

-- 8. METTRE À JOUR can_view_post() ET posts POUR L'AUDIENCE 'group'
CREATE OR REPLACE FUNCTION public.can_view_post(p_post_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_author UUID;
    v_audience TEXT;
    v_group_id UUID;
    v_deleted BOOLEAN;
BEGIN
    SELECT author_id, audience, group_id, is_deleted
    INTO v_author, v_audience, v_group_id, v_deleted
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

    IF v_audience = 'group' AND v_group_id IS NOT NULL AND auth.uid() IS NOT NULL THEN
        RETURN public.is_group_active_member(v_group_id, auth.uid());
    END IF;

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
            OR (auth.uid() IS NOT NULL AND audience = 'group' AND group_id IS NOT NULL AND public.is_group_active_member(group_id, auth.uid()))
        )
    );

DROP POLICY IF EXISTS "Créer une publication" ON public.posts;
CREATE POLICY "Créer une publication"
    ON public.posts FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = author_id
        AND (
            audience <> 'group'
            OR (group_id IS NOT NULL AND public.can_post_in_group(group_id, auth.uid()))
        )
    );

-- 9. FONCTIONS RPC DE GOUVERNANCE SÉCURISÉES
CREATE OR REPLACE FUNCTION public.create_group_with_owner(
    p_name TEXT,
    p_description TEXT DEFAULT '',
    p_category TEXT DEFAULT 'community',
    p_visibility TEXT DEFAULT 'public',
    p_join_policy TEXT DEFAULT 'open',
    p_rules TEXT DEFAULT ''
)
RETURNS UUID AS $$
DECLARE
    v_group_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentification requise';
    END IF;

    INSERT INTO public.groups (name, description, category, visibility, join_policy, owner_id, rules)
    VALUES (TRIM(p_name), COALESCE(p_description, ''), p_category, p_visibility, p_join_policy, auth.uid(), COALESCE(p_rules, ''))
    RETURNING id INTO v_group_id;

    INSERT INTO public.group_members (group_id, user_id, role, status)
    VALUES (v_group_id, auth.uid(), 'owner', 'active');

    INSERT INTO public.group_audit_logs (group_id, actor_id, action, details)
    VALUES (v_group_id, auth.uid(), 'group_created', 'Création du groupe');

    RETURN v_group_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.respond_group_invitation(
    p_invitation_id UUID,
    p_accept BOOLEAN
)
RETURNS VOID AS $$
DECLARE
    v_group_id UUID;
    v_invitee UUID;
BEGIN
    SELECT group_id, invitee_id INTO v_group_id, v_invitee
    FROM public.group_invitations
    WHERE id = p_invitation_id AND status = 'pending';

    IF v_group_id IS NULL OR v_invitee <> auth.uid() THEN
        RAISE EXCEPTION 'Invitation invalide';
    END IF;

    UPDATE public.group_invitations
    SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END
    WHERE id = p_invitation_id;

    IF p_accept THEN
        INSERT INTO public.group_members (group_id, user_id, role, status)
        VALUES (v_group_id, auth.uid(), 'member', 'active')
        ON CONFLICT (group_id, user_id) DO NOTHING;
    END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.review_group_join_request(
    p_request_id UUID,
    p_approve BOOLEAN
)
RETURNS VOID AS $$
DECLARE
    v_group_id UUID;
    v_user_id UUID;
BEGIN
    SELECT group_id, user_id INTO v_group_id, v_user_id
    FROM public.group_join_requests
    WHERE id = p_request_id AND status = 'pending';

    IF v_group_id IS NULL OR NOT public.has_group_role(v_group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator']) THEN
        RAISE EXCEPTION 'Action non autorisée';
    END IF;

    UPDATE public.group_join_requests
    SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        reviewed_by = auth.uid()
    WHERE id = p_request_id;

    IF p_approve THEN
        INSERT INTO public.group_members (group_id, user_id, role, status)
        VALUES (v_group_id, v_user_id, 'member', 'active')
        ON CONFLICT (group_id, user_id) DO NOTHING;

        INSERT INTO public.group_audit_logs (group_id, actor_id, action, target_user_id, details)
        VALUES (v_group_id, auth.uid(), 'member_approved', v_user_id, 'Demande d''adhésion acceptée');
    END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.moderate_group_member(
    p_group_id UUID,
    p_target_user_id UUID,
    p_action TEXT, -- warn | mute | unmute | ban | set_role
    p_mute_hours INT DEFAULT 24,
    p_new_role TEXT DEFAULT NULL,
    p_reason TEXT DEFAULT ''
)
RETURNS VOID AS $$
DECLARE
    v_target_role TEXT;
BEGIN
    IF NOT public.has_group_role(p_group_id, auth.uid(), ARRAY['owner', 'admin', 'moderator']) THEN
        RAISE EXCEPTION 'Permissions insuffisantes';
    END IF;

    SELECT role INTO v_target_role FROM public.group_members
    WHERE group_id = p_group_id AND user_id = p_target_user_id;

    IF v_target_role = 'owner' THEN
        RAISE EXCEPTION 'Impossible de modérer le chef du groupe';
    END IF;

    IF p_action = 'mute' THEN
        UPDATE public.group_members
        SET status = 'muted',
            muted_until = timezone('utc'::text, now()) + make_interval(hours => GREATEST(1, COALESCE(p_mute_hours, 24)))
        WHERE group_id = p_group_id AND user_id = p_target_user_id;
    ELSIF p_action = 'unmute' THEN
        UPDATE public.group_members
        SET status = 'active', muted_until = NULL
        WHERE group_id = p_group_id AND user_id = p_target_user_id;
    ELSIF p_action = 'ban' THEN
        UPDATE public.group_members
        SET status = 'banned'
        WHERE group_id = p_group_id AND user_id = p_target_user_id;
    ELSIF p_action = 'set_role' AND p_new_role IN ('admin', 'moderator', 'member') THEN
        IF NOT public.has_group_role(p_group_id, auth.uid(), ARRAY['owner', 'admin']) THEN
            RAISE EXCEPTION 'Seul le chef ou un admin peut changer les rôles';
        END IF;
        UPDATE public.group_members
        SET role = p_new_role
        WHERE group_id = p_group_id AND user_id = p_target_user_id;
    END IF;

    INSERT INTO public.group_audit_logs (group_id, actor_id, action, target_user_id, details)
    VALUES (p_group_id, auth.uid(), p_action, p_target_user_id, COALESCE(p_reason, ''));
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.transfer_group_ownership(
    p_group_id UUID,
    p_new_owner_id UUID
)
RETURNS VOID AS $$
BEGIN
    IF NOT public.has_group_role(p_group_id, auth.uid(), ARRAY['owner']) THEN
        RAISE EXCEPTION 'Seul le chef du groupe peut transférer la direction';
    END IF;

    IF NOT public.is_group_active_member(p_group_id, p_new_owner_id) THEN
        RAISE EXCEPTION 'Le successeur doit être un membre actif du groupe';
    END IF;

    UPDATE public.group_members SET role = 'admin' WHERE group_id = p_group_id AND user_id = auth.uid();
    UPDATE public.group_members SET role = 'owner' WHERE group_id = p_group_id AND user_id = p_new_owner_id;
    UPDATE public.groups
    SET owner_id = p_new_owner_id,
        owner_last_active_at = timezone('utc'::text, now())
    WHERE id = p_group_id;

    INSERT INTO public.group_audit_logs (group_id, actor_id, action, target_user_id, details)
    VALUES (p_group_id, auth.uid(), 'ownership_transferred', p_new_owner_id, 'Transfert volontaire de direction');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.claim_inactive_group_ownership(p_group_id UUID)
RETURNS VOID AS $$
DECLARE
    v_last_active TIMESTAMPTZ;
    v_old_owner UUID;
BEGIN
    SELECT owner_last_active_at, owner_id INTO v_last_active, v_old_owner
    FROM public.groups WHERE id = p_group_id;

    IF v_last_active IS NULL OR v_last_active > timezone('utc'::text, now()) - interval '30 days' THEN
        RAISE EXCEPTION 'Le chef actuel est toujours considéré actif (inactivité < 30 jours)';
    END IF;

    IF NOT public.has_group_role(p_group_id, auth.uid(), ARRAY['admin', 'moderator']) THEN
        RAISE EXCEPTION 'Seul un administrateur ou modérateur actif peut reprendre la direction';
    END IF;

    UPDATE public.group_members SET role = 'admin' WHERE group_id = p_group_id AND user_id = v_old_owner;
    UPDATE public.group_members SET role = 'owner' WHERE group_id = p_group_id AND user_id = auth.uid();
    UPDATE public.groups
    SET owner_id = auth.uid(),
        owner_last_active_at = timezone('utc'::text, now())
    WHERE id = p_group_id;

    INSERT INTO public.group_audit_logs (group_id, actor_id, action, target_user_id, details)
    VALUES (p_group_id, auth.uid(), 'ownership_claimed_inactive', v_old_owner, 'Reprise de direction après inactivité prolongée (>30j)');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
