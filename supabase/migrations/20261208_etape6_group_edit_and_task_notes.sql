-- ==============================================================================
-- ÉTAPE 6 (COMPLÉMENT) : LOGO/ICÔNE DE GROUPE & NOTE DE FIN DE TÂCHE
-- Date: 2026-12-08
-- ==============================================================================

ALTER TABLE public.groups
    ADD COLUMN IF NOT EXISTS icon_key TEXT NOT NULL DEFAULT 'groups';

ALTER TABLE public.group_tasks
    ADD COLUMN IF NOT EXISTS completion_note TEXT NOT NULL DEFAULT '';

CREATE OR REPLACE FUNCTION public.create_group_with_owner(
    p_name TEXT,
    p_description TEXT DEFAULT '',
    p_category TEXT DEFAULT 'community',
    p_visibility TEXT DEFAULT 'public',
    p_join_policy TEXT DEFAULT 'open',
    p_rules TEXT DEFAULT '',
    p_icon_key TEXT DEFAULT 'groups'
)
RETURNS UUID AS $$
DECLARE
    v_group_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentification requise';
    END IF;

    INSERT INTO public.groups (name, description, category, visibility, join_policy, owner_id, rules, icon_key)
    VALUES (
        TRIM(p_name),
        COALESCE(p_description, ''),
        p_category,
        p_visibility,
        p_join_policy,
        auth.uid(),
        COALESCE(p_rules, ''),
        COALESCE(NULLIF(TRIM(p_icon_key), ''), 'groups')
    )
    RETURNING id INTO v_group_id;

    INSERT INTO public.group_members (group_id, user_id, role, status)
    VALUES (v_group_id, auth.uid(), 'owner', 'active');

    INSERT INTO public.group_audit_logs (group_id, actor_id, action, details)
    VALUES (v_group_id, auth.uid(), 'group_created', 'Création du groupe');

    RETURN v_group_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
