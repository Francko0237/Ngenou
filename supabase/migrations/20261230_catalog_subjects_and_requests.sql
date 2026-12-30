-- Migration: Rich Public Course Catalog (Classes -> Subjects -> Multiple Teacher Courses)
-- & Teacher New Subject Requests with Admin Notification + Approval Workflow.
-- Safe, idempotent migration for project qfthojymggrpdxfhhzii.

-- 1. Expand notifications_type_check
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
    'parent_unlinked'::text,
    'course_shared'::text,
    'subject_request'::text,
    'subject_request_approved'::text,
    'subject_request_rejected'::text
  ]));

-- 2. catalog_subjects table & RLS
CREATE TABLE IF NOT EXISTS public.catalog_subjects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  slug text NOT NULL UNIQUE,
  description text NOT NULL DEFAULT '',
  icon_key text NOT NULL DEFAULT 'book',
  color_hex text NOT NULL DEFAULT '#3B82F6',
  classes text[] NOT NULL DEFAULT '{}'::text[],
  school_levels text[] NOT NULL DEFAULT '{}'::text[],
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_catalog_subjects_classes_gin
  ON public.catalog_subjects USING gin(classes);

CREATE INDEX IF NOT EXISTS idx_catalog_subjects_levels_gin
  ON public.catalog_subjects USING gin(school_levels);

ALTER TABLE public.catalog_subjects ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "catalog_subjects_select_active" ON public.catalog_subjects;
CREATE POLICY "catalog_subjects_select_active"
  ON public.catalog_subjects
  FOR SELECT
  TO authenticated
  USING (is_active = true OR public.is_admin());

DROP POLICY IF EXISTS "catalog_subjects_admin_insert" ON public.catalog_subjects;
CREATE POLICY "catalog_subjects_admin_insert"
  ON public.catalog_subjects
  FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "catalog_subjects_admin_update" ON public.catalog_subjects;
CREATE POLICY "catalog_subjects_admin_update"
  ON public.catalog_subjects
  FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "catalog_subjects_admin_delete" ON public.catalog_subjects;
CREATE POLICY "catalog_subjects_admin_delete"
  ON public.catalog_subjects
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

-- 3. Seed rich default subjects across Primaire, Secondaire, Supérieur
INSERT INTO public.catalog_subjects (name, slug, description, icon_key, color_hex, classes, school_levels)
VALUES
  (
    'Mathématiques',
    'mathematiques',
    'Calcul, algèbre, géométrie, probabilités et analyse.',
    'math',
    '#2563EB',
    ARRAY['SIL','CP','CE1','CE2','CM1','CM2','6ème','5ème','4ème','3ème','2nde','1ère','Terminale','Licence 1','Licence 2','Licence 3','Master'],
    ARRAY['primaire','secondaire','superieur']
  ),
  (
    'Français',
    'francais',
    'Grammaire, conjugaison, orthographe, rédaction et littérature.',
    'language',
    '#DB2777',
    ARRAY['SIL','CP','CE1','CE2','CM1','CM2','6ème','5ème','4ème','3ème','2nde','1ère','Terminale'],
    ARRAY['primaire','secondaire']
  ),
  (
    'Anglais',
    'anglais',
    'Vocabulaire, grammaire, compréhension et expression anglaise.',
    'language',
    '#7C3AED',
    ARRAY['SIL','CP','CE1','CE2','CM1','CM2','6ème','5ème','4ème','3ème','2nde','1ère','Terminale','Licence 1','Licence 2','Licence 3','Master'],
    ARRAY['primaire','secondaire','superieur']
  ),
  (
    'Physique-Chimie',
    'physique-chimie',
    'Mécanique, électricité, optique et réactions chimiques.',
    'science',
    '#0891B2',
    ARRAY['4ème','3ème','2nde','1ère','Terminale','Licence 1','Licence 2'],
    ARRAY['secondaire','superieur']
  ),
  (
    'SVT / Sciences',
    'svt-sciences',
    'Sciences de la vie, corps humain, biologie et environnement.',
    'eco',
    '#16A34A',
    ARRAY['SIL','CP','CE1','CE2','CM1','CM2','6ème','5ème','4ème','3ème','2nde','1ère','Terminale','Licence 1'],
    ARRAY['primaire','secondaire','superieur']
  ),
  (
    'Informatique & Algorithmique',
    'informatique-algorithmique',
    'Bureautique, algorithmique, programmation et systèmes.',
    'code',
    '#4F46E5',
    ARRAY['6ème','5ème','4ème','3ème','2nde','1ère','Terminale','Licence 1','Licence 2','Licence 3','Master'],
    ARRAY['secondaire','superieur']
  ),
  (
    'Histoire-Géographie',
    'histoire-geographie',
    'Civilisations, repères historiques, cartes et territoires.',
    'geography',
    '#D97706',
    ARRAY['CE2','CM1','CM2','6ème','5ème','4ème','3ème','2nde','1ère','Terminale'],
    ARRAY['primaire','secondaire']
  ),
  (
    'Éducation Civique (ECM)',
    'education-civique-ecm',
    'Citoyenneté, droits, institutions et vivre-ensemble.',
    'law',
    '#0D9488',
    ARRAY['CM1','CM2','6ème','5ème','4ème','3ème'],
    ARRAY['primaire','secondaire']
  ),
  (
    'Philosophie',
    'philosophie',
    'Méthodologie, dissertation et grands courants de pensée.',
    'philosophy',
    '#9333EA',
    ARRAY['1ère','Terminale','Licence 1'],
    ARRAY['secondaire','superieur']
  ),
  (
    'Économie & Gestion',
    'economie-gestion',
    'Microéconomie, comptabilité, gestion et entrepreneuriat.',
    'finance',
    '#EA580C',
    ARRAY['2nde','1ère','Terminale','Licence 1','Licence 2','Licence 3','Master'],
    ARRAY['secondaire','superieur']
  )
ON CONFLICT (slug) DO NOTHING;

-- 4. Link teacher_courses to catalog_subjects
ALTER TABLE public.teacher_courses
  ADD COLUMN IF NOT EXISTS subject_id uuid REFERENCES public.catalog_subjects(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_teacher_courses_subject_id
  ON public.teacher_courses(subject_id);

-- 5. catalog_subject_requests table & RLS
CREATE TABLE IF NOT EXISTS public.catalog_subject_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  requester_name text,
  subject_name text NOT NULL,
  description text NOT NULL DEFAULT '',
  icon_key text NOT NULL DEFAULT 'book',
  color_hex text NOT NULL DEFAULT '#3B82F6',
  requested_classes text[] NOT NULL,
  is_multi_class boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])),
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  review_note text,
  approved_subject_id uuid REFERENCES public.catalog_subjects(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_catalog_subject_requests_status
  ON public.catalog_subject_requests(status, created_at DESC);

ALTER TABLE public.catalog_subject_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "catalog_subject_requests_select_own" ON public.catalog_subject_requests;
CREATE POLICY "catalog_subject_requests_select_own"
  ON public.catalog_subject_requests
  FOR SELECT
  TO authenticated
  USING (
    (SELECT auth.uid()) = requester_id
    OR public.is_admin()
  );

DROP POLICY IF EXISTS "catalog_subject_requests_insert_teacher" ON public.catalog_subject_requests;
CREATE POLICY "catalog_subject_requests_insert_teacher"
  ON public.catalog_subject_requests
  FOR INSERT
  TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = requester_id
    AND EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = (SELECT auth.uid())
        AND p.role IN ('teacher', 'admin')
    )
  );

DROP POLICY IF EXISTS "catalog_subject_requests_update_admin" ON public.catalog_subject_requests;
CREATE POLICY "catalog_subject_requests_update_admin"
  ON public.catalog_subject_requests
  FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- 6. Trigger notifying all admins when a teacher proposes a new subject
CREATE OR REPLACE FUNCTION public.notify_admins_subject_request()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id uuid;
  v_classes_text text;
BEGIN
  v_classes_text := array_to_string(NEW.requested_classes, ', ');
  FOR v_admin_id IN SELECT id FROM public.profiles WHERE role = 'admin' LOOP
    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_admin_id,
      NEW.requester_id,
      'subject_request',
      'Nouvelle matière proposée',
      COALESCE(NULLIF(NEW.requester_name, ''), 'Un enseignant')
        || ' propose la matière « ' || NEW.subject_name
        || ' » pour : ' || v_classes_text || '.',
      NEW.id
    );
  END LOOP;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_admins_subject_request() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notify_admins_subject_request ON public.catalog_subject_requests;
CREATE TRIGGER trg_notify_admins_subject_request
  AFTER INSERT ON public.catalog_subject_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_admins_subject_request();

-- 7. Helper to derive school_levels from class array
CREATE OR REPLACE FUNCTION public.derive_levels_from_classes(p_classes text[])
RETURNS text[]
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT ARRAY(
    SELECT DISTINCT lvl FROM (
      SELECT CASE
        WHEN c = ANY (ARRAY['SIL','CP','CE1','CE2','CM1','CM2']) THEN 'primaire'
        WHEN c = ANY (ARRAY['Licence 1','Licence 2','Licence 3','Master']) THEN 'superieur'
        ELSE 'secondaire'
      END AS lvl
      FROM unnest(COALESCE(p_classes, '{}'::text[])) AS c
    ) s
  );
$$;

-- 8. Admin review RPC
CREATE OR REPLACE FUNCTION public.review_catalog_subject_request(
  p_request_id uuid,
  p_approve boolean,
  p_final_name text DEFAULT NULL,
  p_final_classes text[] DEFAULT NULL,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_req public.catalog_subject_requests%ROWTYPE;
  v_name text;
  v_slug text;
  v_classes text[];
  v_levels text[];
  v_subject_id uuid;
  v_clean_note text := NULLIF(trim(COALESCE(p_note, '')), '');
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Action réservée aux administrateurs';
  END IF;

  SELECT * INTO v_req
  FROM public.catalog_subject_requests
  WHERE id = p_request_id AND status = 'pending'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Demande introuvable ou déjà traitée';
  END IF;

  IF p_approve THEN
    v_name := COALESCE(NULLIF(trim(COALESCE(p_final_name, '')), ''), v_req.subject_name);
    v_classes := COALESCE(NULLIF(p_final_classes, '{}'::text[]), v_req.requested_classes);
    v_levels := public.derive_levels_from_classes(v_classes);
    v_slug := trim(BOTH '-' FROM regexp_replace(
      lower(translate(
        v_name,
        'àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ',
        'aaaeeeeiioouuucaaaeeeeiioouuuc'
      )),
      '[^a-z0-9]+',
      '-',
      'g'
    ));
    IF v_slug = '' THEN
      v_slug := 'matiere-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
    END IF;

    INSERT INTO public.catalog_subjects (
      name, slug, description, icon_key, color_hex, classes, school_levels, is_active, created_by
    ) VALUES (
      v_name, v_slug, v_req.description, v_req.icon_key, v_req.color_hex, v_classes, v_levels, true, v_req.requester_id
    )
    ON CONFLICT (slug) DO UPDATE SET
      classes = ARRAY(SELECT DISTINCT unnest(public.catalog_subjects.classes || EXCLUDED.classes)),
      school_levels = ARRAY(SELECT DISTINCT unnest(public.catalog_subjects.school_levels || EXCLUDED.school_levels)),
      is_active = true,
      updated_at = timezone('utc'::text, now())
    RETURNING id INTO v_subject_id;

    UPDATE public.catalog_subject_requests
    SET status = 'approved',
        reviewed_by = auth.uid(),
        review_note = v_clean_note,
        approved_subject_id = v_subject_id,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_request_id;

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_req.requester_id,
      auth.uid(),
      'subject_request_approved',
      'Matière validée !',
      'La matière « ' || v_name || ' » a été ajoutée au catalogue public (' || array_to_string(v_classes, ', ') || ').',
      v_subject_id
    );
  ELSE
    UPDATE public.catalog_subject_requests
    SET status = 'rejected',
        reviewed_by = auth.uid(),
        review_note = v_clean_note,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_request_id;

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (
      v_req.requester_id,
      auth.uid(),
      'subject_request_rejected',
      'Proposition de matière refusée',
      COALESCE(
        CASE WHEN v_clean_note IS NOT NULL THEN 'La matière « ' || v_req.subject_name || ' » n''a pas été retenue. Motif : ' || v_clean_note END,
        'La matière « ' || v_req.subject_name || ' » n''a pas été retenue pour le moment.'
      ),
      p_request_id
    );
  END IF;

  RETURN jsonb_build_object(
    'request_id', p_request_id,
    'approved', p_approve,
    'subject_id', v_subject_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.review_catalog_subject_request(uuid, boolean, text, text[], text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_catalog_subject_request(uuid, boolean, text, text[], text) TO authenticated;
