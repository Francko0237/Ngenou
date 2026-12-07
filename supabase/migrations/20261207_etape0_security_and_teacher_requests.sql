-- ==============================================================================
-- ÉTAPE 0 : CORRECTIFS SÉCURITÉ CRITIQUES & DEMANDES ENSEIGNANT
-- Date: 2026-12-07
-- ==============================================================================

-- 1. VERROUILLER handle_new_user() CONTRE L'AUTO-ÉLÉVATION DE RÔLE
-- Un client ne doit jamais pouvoir s'attribuer 'teacher' ou 'admin' via
-- auth.updateUser(data: {'role': ...}) ou lors de l'inscription.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (
        id,
        username,
        role,
        school_level,
        phone,
        avatar_url
    ) VALUES (
        NEW.id,
        COALESCE(
            NEW.raw_user_meta_data->>'username',
            NEW.raw_user_meta_data->>'full_name',
            NEW.raw_user_meta_data->>'name',
            'Ami'
        ),
        'student',
        NEW.raw_user_meta_data->>'school_level',
        NEW.raw_user_meta_data->>'phone',
        NEW.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO UPDATE SET
        username     = COALESCE(EXCLUDED.username, public.profiles.username),
        -- Sécurité : le rôle existant n'est jamais écrasé par les user_metadata
        role         = public.profiles.role,
        school_level = COALESCE(EXCLUDED.school_level, public.profiles.school_level),
        phone        = COALESCE(EXCLUDED.phone, public.profiles.phone),
        avatar_url   = COALESCE(EXCLUDED.avatar_url, public.profiles.avatar_url),
        updated_at   = timezone('utc'::text, now());

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT OR UPDATE ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_user();

-- 2. VERROUILLER set_user_admin() (empêcher l'appel RPC par un utilisateur normal)
CREATE OR REPLACE FUNCTION public.set_user_admin(target_user_id UUID)
RETURNS void AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
        RAISE EXCEPTION 'Action réservée aux administrateurs';
    END IF;

    UPDATE public.profiles
    SET role = 'admin', updated_at = timezone('utc'::text, now())
    WHERE id = target_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

REVOKE ALL ON FUNCTION public.set_user_admin(UUID) FROM PUBLIC, anon, authenticated;

-- 3. EMPÊCHER LA MODIFICATION DIRECTE DE profiles.role VIA UPDATE CLIENT
CREATE OR REPLACE FUNCTION public.prevent_profile_role_escalation()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
        IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
            RAISE EXCEPTION 'Modification directe du rôle non autorisée';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trg_prevent_profile_role_escalation ON public.profiles;
CREATE TRIGGER trg_prevent_profile_role_escalation
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.prevent_profile_role_escalation();

-- 4. RESTREINDRE LA LECTURE SUR profiles (ne plus exposer phone et ai_pro_quota)
DROP POLICY IF EXISTS "Les profils sont visibles par les utilisateurs authentifiés" ON public.profiles;
DROP POLICY IF EXISTS "Un utilisateur voit son propre profil ou admin" ON public.profiles;
CREATE POLICY "Un utilisateur voit son propre profil ou admin"
    ON public.profiles FOR SELECT
    TO authenticated
    USING (auth.uid() = id OR public.is_admin());

-- 5. RENFORCER LA POLICY INSERT DE teacher_courses (rôle teacher ou admin requis)
DROP POLICY IF EXISTS "Les enseignants peuvent insérer leurs cours" ON public.teacher_courses;
CREATE POLICY "Les enseignants peuvent insérer leurs cours"
    ON public.teacher_courses FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = teacher_id
        AND EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid()
              AND p.role IN ('teacher', 'admin')
        )
    );

-- 6. TABLE teacher_requests (demandes de statut enseignant validées par admin)
CREATE TABLE IF NOT EXISTS public.teacher_requests (
    id            UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name     TEXT,
    subject_areas TEXT,
    motivation    TEXT        NOT NULL,
    status        TEXT        NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
    reviewed_by   UUID        REFERENCES auth.users(id),
    review_note   TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_teacher_requests_user_id ON public.teacher_requests(user_id);
CREATE INDEX IF NOT EXISTS idx_teacher_requests_status ON public.teacher_requests(status);

-- Un seul dossier en attente par utilisateur
CREATE UNIQUE INDEX IF NOT EXISTS uq_teacher_requests_one_pending_per_user
    ON public.teacher_requests(user_id)
    WHERE status = 'pending';

DROP TRIGGER IF EXISTS trg_teacher_requests_updated_at ON public.teacher_requests;
CREATE TRIGGER trg_teacher_requests_updated_at
    BEFORE UPDATE ON public.teacher_requests
    FOR EACH ROW
    EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.teacher_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture ses propres demandes ou admin" ON public.teacher_requests;
CREATE POLICY "Lecture ses propres demandes ou admin"
    ON public.teacher_requests FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id OR public.is_admin());

DROP POLICY IF EXISTS "Créer une demande enseignant en attente" ON public.teacher_requests;
CREATE POLICY "Créer une demande enseignant en attente"
    ON public.teacher_requests FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id AND status = 'pending');

DROP POLICY IF EXISTS "Admin gère les demandes enseignant" ON public.teacher_requests;
CREATE POLICY "Admin gère les demandes enseignant"
    ON public.teacher_requests FOR UPDATE
    TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

-- RPC admin pour approuver/refuser proprement une demande enseignant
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
        SET role = 'teacher', updated_at = timezone('utc'::text, now())
        WHERE id = v_user_id;
    END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
