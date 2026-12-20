-- ============================================================================
-- Signalements côté admin, notifications temps réel et révocation enseignant
-- ============================================================================

-- 1. Étendre les types autorisés sur public.notifications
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
            'direct_message',
            'content_report',
            'teacher_revoked'
        )
    );

-- 2. Étendre public.content_reports (suivi de modération admin)
ALTER TABLE public.content_reports
    ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_note  TEXT;

ALTER TABLE public.content_reports
    DROP CONSTRAINT IF EXISTS content_reports_status_check;

ALTER TABLE public.content_reports
    ADD CONSTRAINT content_reports_status_check
    CHECK (status IN ('pending', 'reviewed', 'dismissed', 'action_taken'));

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

-- 3. Trigger : notifier les administrateurs lors d'un nouveau signalement
CREATE OR REPLACE FUNCTION public.notify_admins_on_content_report()
RETURNS TRIGGER AS $$
DECLARE
    v_admin_id UUID;
    v_target_label TEXT;
BEGIN
    v_target_label := CASE NEW.target_type
        WHEN 'user' THEN 'un utilisateur'
        WHEN 'post' THEN 'une publication'
        WHEN 'comment' THEN 'un commentaire'
        ELSE 'un contenu'
    END;

    FOR v_admin_id IN
        SELECT id FROM public.profiles
        WHERE role = 'admin' AND id <> NEW.reporter_id
    LOOP
        INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
        VALUES (
            v_admin_id,
            NEW.reporter_id,
            'content_report',
            'Nouveau signalement (' || v_target_label || ')',
            COALESCE(NULLIF(trim(NEW.reason), ''), 'Contenu signalé à vérifier'),
            NEW.id
        );
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trg_notify_admins_on_content_report ON public.content_reports;
CREATE TRIGGER trg_notify_admins_on_content_report
    AFTER INSERT ON public.content_reports
    FOR EACH ROW
    EXECUTE FUNCTION public.notify_admins_on_content_report();

-- 4. RPC Admin : révoquer le statut enseignant (remet l'utilisateur en 'student')
CREATE OR REPLACE FUNCTION public.admin_revoke_teacher_role(
    p_user_id UUID,
    p_reason TEXT DEFAULT ''
)
RETURNS VOID AS $$
DECLARE
    v_target_role TEXT;
    v_note TEXT;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Action réservée aux administrateurs';
    END IF;

    IF p_user_id = auth.uid() THEN
        RAISE EXCEPTION 'Vous ne pouvez pas révoquer votre propre compte administrateur';
    END IF;

    SELECT role INTO v_target_role
    FROM public.profiles
    WHERE id = p_user_id;

    IF v_target_role IS NULL THEN
        RAISE EXCEPTION 'Utilisateur introuvable';
    END IF;

    IF v_target_role = 'admin' THEN
        RAISE EXCEPTION 'Impossible de révoquer un administrateur';
    END IF;

    v_note := COALESCE(
        NULLIF(trim(p_reason), ''),
        'Statut enseignant révoqué par un administrateur'
    );

    UPDATE public.profiles
    SET role = 'student',
        updated_at = timezone('utc'::text, now())
    WHERE id = p_user_id;

    UPDATE auth.users
    SET raw_user_meta_data =
        COALESCE(raw_user_meta_data, '{}'::jsonb) || '{"role": "student"}'::jsonb
    WHERE id = p_user_id;

    UPDATE public.teacher_requests
    SET status = 'rejected',
        reviewed_by = auth.uid(),
        review_note = v_note,
        updated_at = timezone('utc'::text, now())
    WHERE user_id = p_user_id AND status = 'approved';

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
        p_user_id,
        auth.uid(),
        'teacher_revoked',
        'Statut enseignant révoqué',
        v_note,
        p_user_id
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- 5. RPCs Admin : suppression douce d'une publication ou d'un commentaire signalé
CREATE OR REPLACE FUNCTION public.admin_delete_reported_post(p_post_id UUID)
RETURNS VOID AS $$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Action réservée aux administrateurs';
    END IF;

    UPDATE public.posts
    SET is_deleted = true
    WHERE id = p_post_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION public.admin_delete_reported_comment(p_comment_id UUID)
RETURNS VOID AS $$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Action réservée aux administrateurs';
    END IF;

    UPDATE public.post_comments
    SET is_deleted = true
    WHERE id = p_comment_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
