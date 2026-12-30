-- Migration: Parent Monitoring Space, 10-digit Student Codes, Exact School Grades,
-- Unified Account Onboarding & Teacher Request Notifications.
-- Safe, idempotent migration for project qfthojymggrpdxfhhzii.

-- 1. Profiles: allow 'parent' role + add student_code, school_grade, onboarding_completed
ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_role_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role = ANY (ARRAY['student'::text, 'teacher'::text, 'admin'::text, 'parent'::text]));

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS student_code text,
  ADD COLUMN IF NOT EXISTS school_grade text,
  ADD COLUMN IF NOT EXISTS onboarding_completed boolean NOT NULL DEFAULT false;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'profiles_student_code_key'
      AND conrelid = 'public.profiles'::regclass
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_student_code_key UNIQUE (student_code);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'profiles_student_code_format_check'
      AND conrelid = 'public.profiles'::regclass
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_student_code_format_check
      CHECK (student_code IS NULL OR student_code ~ '^[0-9]{10}$');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'profiles_school_grade_check'
      AND conrelid = 'public.profiles'::regclass
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_school_grade_check
      CHECK (
        school_grade IS NULL OR school_grade = ANY (ARRAY[
          'primaire'::text,
          '6eme'::text,
          '5eme'::text,
          '4eme'::text,
          '3eme'::text,
          '2nde'::text,
          '1ere'::text,
          'terminale'::text,
          'superieur'::text
        ])
      );
  END IF;
END $$;

-- 2. Unique 10-digit student code generator
CREATE OR REPLACE FUNCTION public.generate_unique_student_code()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_code text;
  v_exists boolean;
BEGIN
  LOOP
    v_code := (1 + floor(random() * 9))::int::text
              || lpad(floor(random() * 1000000000)::bigint::text, 9, '0');
    SELECT EXISTS (
      SELECT 1 FROM public.profiles WHERE student_code = v_code
    ) INTO v_exists;
    EXIT WHEN NOT v_exists;
  END LOOP;
  RETURN v_code;
END;
$$;

REVOKE ALL ON FUNCTION public.generate_unique_student_code() FROM PUBLIC, anon, authenticated;

-- Backfill existing profiles safely (existing users remain onboarded)
UPDATE public.profiles
SET onboarding_completed = true
WHERE onboarding_completed = false;

UPDATE public.profiles
SET student_code = public.generate_unique_student_code()
WHERE role = 'student' AND student_code IS NULL;

UPDATE public.profiles
SET school_grade = 'primaire'
WHERE school_level = 'primaire' AND school_grade IS NULL;

UPDATE public.profiles
SET school_grade = 'superieur'
WHERE school_level = 'superieur' AND school_grade IS NULL;

-- 3. Update handle_new_user trigger to generate student_code & track onboarding_completed
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_grade text;
  v_level text;
  v_onboarded boolean;
BEGIN
  v_grade := NULLIF(NEW.raw_user_meta_data->>'school_grade', '');
  IF v_grade IS NOT NULL AND v_grade NOT IN (
    'primaire','6eme','5eme','4eme','3eme','2nde','1ere','terminale','superieur'
  ) THEN
    v_grade := NULL;
  END IF;

  v_level := NULLIF(NEW.raw_user_meta_data->>'school_level', '');
  IF v_level IS NULL AND v_grade IS NOT NULL THEN
    v_level := CASE
      WHEN v_grade = 'primaire' THEN 'primaire'
      WHEN v_grade = 'superieur' THEN 'superieur'
      ELSE 'secondaire'
    END;
  END IF;

  v_onboarded := COALESCE((NEW.raw_user_meta_data->>'onboarding_completed')::boolean, false);

  INSERT INTO public.profiles (
    id,
    username,
    role,
    school_level,
    school_grade,
    phone,
    avatar_url,
    student_code,
    onboarding_completed
  ) VALUES (
    NEW.id,
    COALESCE(
      NEW.raw_user_meta_data->>'username',
      NEW.raw_user_meta_data->>'full_name',
      NEW.raw_user_meta_data->>'name',
      'Ami'
    ),
    'student',
    v_level,
    v_grade,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'avatar_url',
    public.generate_unique_student_code(),
    v_onboarded
  )
  ON CONFLICT (id) DO UPDATE SET
    username             = COALESCE(EXCLUDED.username, public.profiles.username),
    -- Sécurité : le rôle, le code élève et le statut d'onboarding existants ne sont jamais écrasés
    role                 = public.profiles.role,
    student_code         = COALESCE(public.profiles.student_code, EXCLUDED.student_code),
    onboarding_completed = public.profiles.onboarding_completed,
    school_level         = COALESCE(public.profiles.school_level, EXCLUDED.school_level),
    school_grade         = COALESCE(public.profiles.school_grade, EXCLUDED.school_grade),
    phone                = COALESCE(EXCLUDED.phone, public.profiles.phone),
    avatar_url           = COALESCE(EXCLUDED.avatar_url, public.profiles.avatar_url),
    updated_at           = timezone('utc'::text, now());

  RETURN NEW;
END;
$$;

-- 4. Allow safe student -> parent transition ONLY via complete_account_setup RPC
CREATE OR REPLACE FUNCTION public.prevent_profile_role_escalation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.role IS DISTINCT FROM OLD.role THEN
    IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
      IF OLD.role = 'student'
         AND NEW.role = 'parent'
         AND COALESCE(current_setting('app.allow_parent_onboarding', true), '') = 'true' THEN
        RETURN NEW;
      END IF;
      RAISE EXCEPTION 'Modification directe du rôle non autorisée';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

-- 5. Expand notifications_type_check
ALTER TABLE public.notifications
  DROP CONSTRAINT IF EXISTS notifications_type_check;

ALTER TABLE public.notifications
  ADD CONSTRAINT notifications_type_check
  CHECK (type = ANY (ARRAY[
    'friend_request'::text,
    'friend_accepted'::text,
    'post_comment'::text,
    'post_reaction'::text,
    'new_course'::text,
    'teacher_approved'::text,
    'direct_message'::text,
    'content_report'::text,
    'teacher_revoked'::text,
    'teacher_request_pending'::text,
    'teacher_rejected'::text,
    'parent_linked'::text,
    'parent_unlinked'::text
  ]));

-- 6. parent_student_links table & RLS
CREATE TABLE IF NOT EXISTS public.parent_student_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  student_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT parent_student_links_unique UNIQUE (parent_id, student_id),
  CONSTRAINT parent_student_links_not_self CHECK (parent_id <> student_id)
);

CREATE INDEX IF NOT EXISTS idx_parent_student_links_parent_id
  ON public.parent_student_links(parent_id);

CREATE INDEX IF NOT EXISTS idx_parent_student_links_student_id
  ON public.parent_student_links(student_id);

ALTER TABLE public.parent_student_links ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "parent_student_links_select_own" ON public.parent_student_links;
CREATE POLICY "parent_student_links_select_own"
  ON public.parent_student_links
  FOR SELECT
  TO authenticated
  USING (
    (SELECT auth.uid()) = parent_id
    OR (SELECT auth.uid()) = student_id
    OR public.is_admin()
  );

DROP POLICY IF EXISTS "parent_student_links_delete_own" ON public.parent_student_links;
CREATE POLICY "parent_student_links_delete_own"
  ON public.parent_student_links
  FOR DELETE
  TO authenticated
  USING (
    (SELECT auth.uid()) = parent_id
    OR (SELECT auth.uid()) = student_id
    OR public.is_admin()
  );

-- 7. Eligibility helper (Primaire & Collège 6e-3e only)
CREATE OR REPLACE FUNCTION public.is_parent_monitoring_eligible(
  p_school_level text,
  p_school_grade text
)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT COALESCE(
    p_school_grade = ANY (ARRAY['primaire'::text, '6eme'::text, '5eme'::text, '4eme'::text, '3eme'::text])
    OR (p_school_grade IS NULL AND p_school_level = 'primaire'),
    false
  );
$$;

GRANT EXECUTE ON FUNCTION public.is_parent_monitoring_eligible(text, text) TO authenticated;

-- 8. Unified Account Setup RPC
CREATE OR REPLACE FUNCTION public.complete_account_setup(
  p_role text,
  p_school_level text DEFAULT NULL,
  p_school_grade text DEFAULT NULL,
  p_username text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_grade text := NULLIF(trim(COALESCE(p_school_grade, '')), '');
  v_level text := NULLIF(trim(COALESCE(p_school_level, '')), '');
  v_clean_username text := NULLIF(trim(COALESCE(p_username, '')), '');
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  IF p_role NOT IN ('student', 'parent') THEN
    RAISE EXCEPTION 'Rôle invalide';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profil introuvable';
  END IF;

  IF p_role = 'parent' THEN
    IF v_profile.role NOT IN ('student', 'parent') THEN
      RAISE EXCEPTION 'Impossible de changer ce compte en parent';
    END IF;

    IF EXISTS (SELECT 1 FROM public.parent_student_links WHERE student_id = v_uid) THEN
      RAISE EXCEPTION 'Ce compte élève est déjà lié à un parent';
    END IF;

    PERFORM set_config('app.allow_parent_onboarding', 'true', true);

    UPDATE public.profiles
    SET role                 = 'parent',
        school_level         = NULL,
        school_grade         = NULL,
        student_code         = NULL,
        username             = COALESCE(v_clean_username, username),
        onboarding_completed = true,
        updated_at           = timezone('utc'::text, now())
    WHERE id = v_uid
    RETURNING jsonb_build_object(
      'role', role,
      'school_level', school_level,
      'school_grade', school_grade,
      'student_code', student_code,
      'onboarding_completed', onboarding_completed
    ) INTO v_result;
  ELSE
    IF v_grade IS NOT NULL AND v_grade NOT IN (
      'primaire','6eme','5eme','4eme','3eme','2nde','1ere','terminale','superieur'
    ) THEN
      RAISE EXCEPTION 'Classe invalide';
    END IF;

    IF v_grade IS NOT NULL THEN
      v_level := CASE
        WHEN v_grade = 'primaire' THEN 'primaire'
        WHEN v_grade = 'superieur' THEN 'superieur'
        ELSE 'secondaire'
      END;
    ELSIF v_level IS NULL THEN
      v_level := 'secondaire';
    END IF;

    UPDATE public.profiles
    SET school_level         = v_level,
        school_grade         = v_grade,
        student_code         = COALESCE(student_code, public.generate_unique_student_code()),
        username             = COALESCE(v_clean_username, username),
        onboarding_completed = true,
        updated_at           = timezone('utc'::text, now())
    WHERE id = v_uid
    RETURNING jsonb_build_object(
      'role', role,
      'school_level', school_level,
      'school_grade', school_grade,
      'student_code', student_code,
      'onboarding_completed', onboarding_completed
    ) INTO v_result;
  END IF;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.complete_account_setup(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_account_setup(text, text, text, text) TO authenticated;

-- 9. Student code regeneration
CREATE OR REPLACE FUNCTION public.regenerate_student_code()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_new_code text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  SELECT role INTO v_role FROM public.profiles WHERE id = v_uid;
  IF v_role IS DISTINCT FROM 'student' THEN
    RAISE EXCEPTION 'Action réservée aux élèves';
  END IF;

  v_new_code := public.generate_unique_student_code();
  UPDATE public.profiles
  SET student_code = v_new_code,
      updated_at = timezone('utc'::text, now())
  WHERE id = v_uid;

  RETURN v_new_code;
END;
$$;

REVOKE ALL ON FUNCTION public.regenerate_student_code() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.regenerate_student_code() TO authenticated;

-- 10. Link child by 10-digit student code
CREATE OR REPLACE FUNCTION public.link_child_by_student_code(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_caller_role text;
  v_parent_name text;
  v_clean_code text;
  v_student public.profiles%ROWTYPE;
  v_inserted_id uuid;
  v_already_linked boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  SELECT role, username INTO v_caller_role, v_parent_name
  FROM public.profiles
  WHERE id = v_uid;

  IF v_caller_role NOT IN ('parent', 'admin') THEN
    RAISE EXCEPTION 'Action réservée aux comptes parents';
  END IF;

  v_clean_code := regexp_replace(COALESCE(p_code, ''), '\D', '', 'g');
  IF length(v_clean_code) <> 10 THEN
    RAISE EXCEPTION 'CODE_INVALID';
  END IF;

  SELECT * INTO v_student
  FROM public.profiles
  WHERE student_code = v_clean_code
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CODE_NOT_FOUND';
  END IF;

  IF v_student.id = v_uid OR v_student.role <> 'student' THEN
    RAISE EXCEPTION 'INVALID_STUDENT';
  END IF;

  IF v_student.school_grade IS NULL AND v_student.school_level = 'secondaire' THEN
    RAISE EXCEPTION 'GRADE_REQUIRED';
  END IF;

  IF NOT public.is_parent_monitoring_eligible(v_student.school_level, v_student.school_grade) THEN
    RAISE EXCEPTION 'GRADE_NOT_ELIGIBLE';
  END IF;

  INSERT INTO public.parent_student_links (parent_id, student_id)
  VALUES (v_uid, v_student.id)
  ON CONFLICT (parent_id, student_id) DO NOTHING
  RETURNING id INTO v_inserted_id;

  IF v_inserted_id IS NULL THEN
    v_already_linked := true;
    SELECT id INTO v_inserted_id
    FROM public.parent_student_links
    WHERE parent_id = v_uid AND student_id = v_student.id;
  ELSE
    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_student.id,
      v_uid,
      'parent_linked',
      'Suivi parental activé',
      COALESCE(NULLIF(v_parent_name, ''), 'Un parent') || ' suit désormais votre progression scolaire sur Ngenou.',
      v_inserted_id
    );
  END IF;

  RETURN jsonb_build_object(
    'link_id', v_inserted_id,
    'student_id', v_student.id,
    'username', COALESCE(v_student.username, 'Élève'),
    'avatar_url', v_student.avatar_url,
    'school_level', v_student.school_level,
    'school_grade', v_student.school_grade,
    'already_linked', v_already_linked
  );
END;
$$;

REVOKE ALL ON FUNCTION public.link_child_by_student_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_child_by_student_code(text) TO authenticated;

-- 11. Unlink parent / student
CREATE OR REPLACE FUNCTION public.unlink_parent_student(p_link_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_link public.parent_student_links%ROWTYPE;
  v_actor_name text;
  v_target_user uuid;
  v_msg text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  SELECT * INTO v_link FROM public.parent_student_links WHERE id = p_link_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lien introuvable';
  END IF;

  IF v_uid <> v_link.parent_id AND v_uid <> v_link.student_id AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'Non autorisé';
  END IF;

  SELECT username INTO v_actor_name FROM public.profiles WHERE id = v_uid;

  DELETE FROM public.parent_student_links WHERE id = p_link_id;

  IF v_uid = v_link.student_id THEN
    v_target_user := v_link.parent_id;
    v_msg := COALESCE(NULLIF(v_actor_name, ''), 'Votre enfant') || ' a retiré l''accès au suivi parental.';
  ELSE
    v_target_user := v_link.student_id;
    v_msg := COALESCE(NULLIF(v_actor_name, ''), 'Un parent') || ' a retiré le suivi parental sur votre compte.';
  END IF;

  INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
  VALUES (
    v_target_user,
    v_uid,
    'parent_unlinked',
    'Suivi parental retiré',
    v_msg,
    p_link_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.unlink_parent_student(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unlink_parent_student(uuid) TO authenticated;

-- 12. List linked parents for current student
CREATE OR REPLACE FUNCTION public.get_my_linked_parents()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'link_id', l.id,
        'parent_id', l.parent_id,
        'username', COALESCE(p.username, 'Parent'),
        'avatar_url', p.avatar_url,
        'created_at', l.created_at
      )
      ORDER BY l.created_at DESC
    ),
    '[]'::jsonb
  )
  FROM public.parent_student_links l
  JOIN public.profiles p ON p.id = l.parent_id
  WHERE l.student_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION public.get_my_linked_parents() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_linked_parents() TO authenticated;

-- 13. Parent children overview RPC
CREATE OR REPLACE FUNCTION public.get_parent_children_overview()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'link_id', l.id,
        'student_id', p.id,
        'username', COALESCE(p.username, 'Élève'),
        'avatar_url', p.avatar_url,
        'school_level', p.school_level,
        'school_grade', p.school_grade,
        'avg_score_pct', COALESCE((
          SELECT ROUND(AVG(s.pourcentage)::numeric, 1)
          FROM public.scores s
          WHERE s.user_id = p.id AND s.is_deleted = false
        ), 0),
        'completed_notions', COALESCE((
          SELECT COUNT(*)
          FROM public.progression pr
          WHERE pr.user_id = p.id
            AND pr.is_deleted = false
            AND pr.statut IN ('maitrise', 'termine', 'completed')
        ), 0),
        'total_notions', COALESCE((
          SELECT COUNT(*)
          FROM public.progression pr
          WHERE pr.user_id = p.id AND pr.is_deleted = false
        ), 0),
        'daily_challenges_count', COALESCE((
          SELECT COUNT(*)
          FROM public.defis_quotidiens_sessions d
          WHERE d.user_id = p.id AND d.is_deleted = false AND d.completed = true
        ), 0),
        'completed_tasks', COALESCE((
          SELECT COUNT(*)
          FROM public.taches_revision t
          WHERE t.user_id = p.id AND t.is_deleted = false AND t.status IN ('done', 'completed')
        ), 0),
        'pending_tasks', COALESCE((
          SELECT COUNT(*)
          FROM public.taches_revision t
          WHERE t.user_id = p.id AND t.is_deleted = false AND t.status NOT IN ('done', 'completed', 'cancelled')
        ), 0),
        'badges_count', COALESCE((
          SELECT COUNT(*)
          FROM public.badges b
          WHERE b.user_id = p.id AND COALESCE(b.is_deleted, false) = false
        ), 0),
        'private_courses_count', COALESCE((
          SELECT COUNT(*)
          FROM public.cours_personnalises cp
          WHERE cp.user_id = p.id AND cp.is_deleted = false
        ), 0),
        'following_count', COALESCE((
          SELECT COUNT(*)
          FROM public.user_follows uf
          WHERE uf.follower_id = p.id
        ), 0),
        'groups_count', COALESCE((
          SELECT COUNT(*)
          FROM public.group_members gm
          WHERE gm.user_id = p.id AND gm.status = 'active'
        ), 0),
        'last_activity_at', GREATEST(
          (SELECT MAX(pr.updated_at) FROM public.progression pr WHERE pr.user_id = p.id AND pr.is_deleted = false),
          (SELECT MAX(s.updated_at) FROM public.scores s WHERE s.user_id = p.id AND s.is_deleted = false),
          (SELECT MAX(d.updated_at) FROM public.defis_quotidiens_sessions d WHERE d.user_id = p.id AND d.is_deleted = false)
        )
      )
      ORDER BY l.created_at DESC
    ),
    '[]'::jsonb
  )
  FROM public.parent_student_links l
  JOIN public.profiles p ON p.id = l.student_id
  WHERE l.parent_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION public.get_parent_children_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_parent_children_overview() TO authenticated;

-- 14. Child full monitoring detail RPC (NEVER exposes DMs, group messages, or AI chat)
CREATE OR REPLACE FUNCTION public.get_child_monitoring_detail(p_student_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_student public.profiles%ROWTYPE;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.parent_student_links
    WHERE parent_id = v_uid AND student_id = p_student_id
  ) AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'Accès non autorisé à ce profil élève';
  END IF;

  SELECT * INTO v_student FROM public.profiles WHERE id = p_student_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Élève introuvable';
  END IF;

  SELECT jsonb_build_object(
    'profile', jsonb_build_object(
      'id', v_student.id,
      'username', COALESCE(v_student.username, 'Élève'),
      'avatar_url', v_student.avatar_url,
      'school_level', v_student.school_level,
      'school_grade', v_student.school_grade,
      'created_at', v_student.created_at
    ),
    'progression', jsonb_build_object(
      'notions', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'matiere_id', pr.matiere_id,
            'notion_id', pr.notion_id,
            'statut', pr.statut,
            'nb_exercices_reussis', COALESCE(pr.nb_exercices_reussis, 0),
            'nb_exercices_total', COALESCE(pr.nb_exercices_total, 0),
            'derniere_activite', pr.derniere_activite,
            'updated_at', pr.updated_at
          )
          ORDER BY pr.updated_at DESC NULLS LAST
        )
        FROM public.progression pr
        WHERE pr.user_id = p_student_id AND pr.is_deleted = false
      ), '[]'::jsonb),
      'scores', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'matiere_id', s.matiere_id,
            'notion_id', s.notion_id,
            'exercice_id', s.exercice_id,
            'score', s.score,
            'total', s.total,
            'pourcentage', s.pourcentage,
            'date_tentative', s.date_tentative,
            'tentative_num', s.tentative_num
          )
          ORDER BY s.updated_at DESC NULLS LAST
        )
        FROM (
          SELECT * FROM public.scores
          WHERE user_id = p_student_id AND is_deleted = false
          ORDER BY updated_at DESC NULLS LAST
          LIMIT 60
        ) s
      ), '[]'::jsonb),
      'daily_sessions', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'date', d.date,
            'score', d.score,
            'total', d.total,
            'inclut_algo', d.inclut_algo,
            'completed', d.completed
          )
          ORDER BY d.date DESC
        )
        FROM (
          SELECT * FROM public.defis_quotidiens_sessions
          WHERE user_id = p_student_id AND is_deleted = false
          ORDER BY date DESC
          LIMIT 30
        ) d
      ), '[]'::jsonb),
      'tasks', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', t.id,
            'matiere_id', t.matiere_id,
            'matiere_nom', t.matiere_nom,
            'title', t.title,
            'scheduled_at', t.scheduled_at,
            'duration_minutes', t.duration_minutes,
            'status', t.status,
            'priority', t.priority,
            'activity_type', t.activity_type
          )
          ORDER BY t.scheduled_at DESC
        )
        FROM (
          SELECT * FROM public.taches_revision
          WHERE user_id = p_student_id AND is_deleted = false
          ORDER BY scheduled_at DESC
          LIMIT 50
        ) t
      ), '[]'::jsonb),
      'badges', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', b.id,
            'nom', b.nom,
            'description', b.description,
            'icone', b.icone,
            'category', b.category,
            'unlocked_at', b.unlocked_at
          )
          ORDER BY b.unlocked_at DESC NULLS LAST
        )
        FROM public.badges b
        WHERE b.user_id = p_student_id AND COALESCE(b.is_deleted, false) = false
      ), '[]'::jsonb)
    ),
    'courses', jsonb_build_object(
      'private_courses', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'matiere_id', cp.matiere_id,
            'json_data', cp.json_data,
            'date_creation', cp.date_creation,
            'date_modification', cp.date_modification
          )
          ORDER BY cp.updated_at DESC NULLS LAST
        )
        FROM public.cours_personnalises cp
        WHERE cp.user_id = p_student_id AND cp.is_deleted = false
      ), '[]'::jsonb),
      'public_courses', COALESCE((
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', tc.id,
            'matiere_id', tc.matiere_id,
            'teacher_name', tc.teacher_name,
            'titre', tc.titre,
            'description', tc.description,
            'school_level', tc.school_level,
            'classe', tc.classe,
            'matiere_nom', tc.matiere_nom,
            'icone', tc.icone,
            'couleur', tc.couleur,
            'duration_minutes', tc.duration_minutes,
            'cover_image_url', tc.cover_image_url,
            'downloads_count', tc.downloads_count,
            'json_data', tc.json_data
          )
          ORDER BY tc.downloads_count DESC, tc.created_at DESC
        )
        FROM (
          SELECT tc2.*
          FROM public.teacher_courses tc2
          WHERE tc2.is_published = true
            AND (
              tc2.matiere_id IN (
                SELECT pr.matiere_id FROM public.progression pr WHERE pr.user_id = p_student_id AND pr.is_deleted = false
                UNION
                SELECT s.matiere_id FROM public.scores s WHERE s.user_id = p_student_id AND s.is_deleted = false
                UNION
                SELECT cp.matiere_id FROM public.cours_personnalises cp WHERE cp.user_id = p_student_id AND cp.is_deleted = false
              )
              OR tc2.school_level = v_student.school_level
              OR tc2.classe = v_student.school_grade
            )
          ORDER BY tc2.downloads_count DESC, tc2.created_at DESC
          LIMIT 60
        ) tc
      ), '[]'::jsonb)
    ),
    'following', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', pp.id,
          'username', COALESCE(pp.username, 'Membre'),
          'avatar_url', pp.avatar_url,
          'role', pp.role,
          'is_verified', COALESCE(pp.is_verified, false),
          'school_level', pp.school_level,
          'bio', pp.bio,
          'followed_at', uf.created_at
        )
        ORDER BY uf.created_at DESC
      )
      FROM public.user_follows uf
      JOIN public.profiles_public pp ON pp.id = uf.following_id
      WHERE uf.follower_id = p_student_id
    ), '[]'::jsonb),
    'groups', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', g.id,
          'name', g.name,
          'description', g.description,
          'category', g.category,
          'visibility', g.visibility,
          'cover_url', g.cover_url,
          'icon_key', g.icon_key,
          'member_role', gm.role,
          'joined_at', gm.joined_at,
          'members_count', (
            SELECT COUNT(*) FROM public.group_members gm2
            WHERE gm2.group_id = g.id AND gm2.status = 'active'
          )
        )
        ORDER BY gm.joined_at DESC
      )
      FROM public.group_members gm
      JOIN public.groups g ON g.id = gm.group_id
      WHERE gm.user_id = p_student_id AND gm.status = 'active'
    ), '[]'::jsonb)
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_child_monitoring_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_child_monitoring_detail(uuid) TO authenticated;

-- 15. Trigger notifying user immediately when a teacher request is submitted
CREATE OR REPLACE FUNCTION public.notify_teacher_request_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
  VALUES (
    NEW.user_id,
    NEW.user_id,
    'teacher_request_pending',
    'Demande Enseignant en cours',
    'Votre demande d''accès Enseignant et vos justificatifs ont bien été transmis. Vous serez notifié dès la décision de l''administration.',
    NEW.id
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_teacher_request_insert ON public.teacher_requests;
CREATE TRIGGER trg_notify_teacher_request_insert
  AFTER INSERT ON public.teacher_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_teacher_request_insert();

-- 16. Update review_teacher_request to notify applicant and return metadata for Brevo email
DROP FUNCTION IF EXISTS public.review_teacher_request(uuid, boolean, text);

CREATE OR REPLACE FUNCTION public.review_teacher_request(
  p_request_id uuid,
  p_approve boolean,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid;
  v_full_name text;
  v_email text;
  v_clean_note text := NULLIF(trim(COALESCE(p_note, '')), '');
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Action réservée aux administrateurs';
  END IF;

  SELECT user_id, full_name INTO v_user_id, v_full_name
  FROM public.teacher_requests
  WHERE id = p_request_id AND status = 'pending';

  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Demande introuvable ou déjà traitée';
  END IF;

  UPDATE public.teacher_requests
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      reviewed_by = auth.uid(),
      review_note = v_clean_note,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_request_id;

  IF p_approve THEN
    UPDATE public.profiles
    SET role = 'teacher',
        is_verified = true,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_user_id;

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_user_id,
      auth.uid(),
      'teacher_approved',
      'Statut Enseignant approuvé !',
      COALESCE(
        CASE WHEN v_clean_note IS NOT NULL THEN 'Félicitations ! Votre accès Enseignant est actif. Note : ' || v_clean_note END,
        'Félicitations ! Votre demande a été acceptée. L''onglet Enseignant est désormais disponible dans votre barre de navigation.'
      ),
      p_request_id
    );
  ELSE
    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_user_id,
      auth.uid(),
      'teacher_rejected',
      'Demande Enseignant refusée',
      COALESCE(
        CASE WHEN v_clean_note IS NOT NULL THEN 'Votre demande n''a pas pu être validée. Motif : ' || v_clean_note END,
        'Votre demande n''a pas pu être validée pour le moment. Vous pouvez soumettre un nouveau justificatif depuis votre profil.'
      ),
      p_request_id
    );
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  RETURN jsonb_build_object(
    'user_id', v_user_id,
    'email', v_email,
    'full_name', COALESCE(v_full_name, 'Enseignant'),
    'approved', p_approve
  );
END;
$$;

REVOKE ALL ON FUNCTION public.review_teacher_request(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_teacher_request(uuid, boolean, text) TO authenticated;
