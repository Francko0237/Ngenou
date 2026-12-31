-- Allow teachers to create courses linked to a pending catalog subject request,
-- keeping them private in Teacher Space until an admin approves the subject.

ALTER TABLE public.teacher_courses
  ADD COLUMN IF NOT EXISTS pending_subject_request_id uuid
    REFERENCES public.catalog_subject_requests(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_teacher_courses_pending_subject_req
  ON public.teacher_courses(pending_subject_request_id)
  WHERE pending_subject_request_id IS NOT NULL;

DROP POLICY IF EXISTS "Les enseignants peuvent modifier leurs cours" ON public.teacher_courses;
CREATE POLICY "Les enseignants peuvent modifier leurs cours"
  ON public.teacher_courses
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = teacher_id)
  WITH CHECK (
    auth.uid() = teacher_id
    AND (is_published = false OR pending_subject_request_id IS NULL)
  );

DROP POLICY IF EXISTS "Les enseignants peuvent insérer leurs cours" ON public.teacher_courses;
CREATE POLICY "Les enseignants peuvent insérer leurs cours"
  ON public.teacher_courses
  FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = teacher_id
    AND (is_published = false OR pending_subject_request_id IS NULL)
    AND EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = ANY (ARRAY['teacher'::text, 'admin'::text])
    )
  );

CREATE OR REPLACE FUNCTION public.review_catalog_subject_request(
  p_request_id uuid,
  p_approve boolean,
  p_final_name text DEFAULT NULL::text,
  p_final_classes text[] DEFAULT NULL::text[],
  p_note text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_req public.catalog_subject_requests%ROWTYPE;
  v_name text; v_slug text; v_classes text[]; v_levels text[]; v_subject_id uuid;
  v_clean_note text := NULLIF(trim(COALESCE(p_note, '')), '');
  v_published_courses int := 0;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'Action réservée aux administrateurs'; END IF;
  SELECT * INTO v_req FROM public.catalog_subject_requests WHERE id = p_request_id AND status = 'pending' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Demande introuvable ou déjà traitée'; END IF;

  IF p_approve THEN
    v_name := COALESCE(NULLIF(trim(COALESCE(p_final_name, '')), ''), v_req.subject_name);
    v_classes := COALESCE(NULLIF(p_final_classes, '{}'::text[]), v_req.requested_classes);
    v_levels := public.derive_levels_from_classes(v_classes);
    v_slug := trim(BOTH '-' FROM regexp_replace(lower(translate(v_name,'àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ','aaaeeeeiioouuucaaaeeeeiioouuuc')),'[^a-z0-9]+','-','g'));
    IF v_slug = '' THEN v_slug := 'matiere-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8); END IF;

    INSERT INTO public.catalog_subjects (name, slug, description, icon_key, color_hex, classes, school_levels, is_active, created_by)
    VALUES (v_name, v_slug, v_req.description, v_req.icon_key, v_req.color_hex, v_classes, v_levels, true, v_req.requester_id)
    ON CONFLICT (slug) DO UPDATE SET
      classes = ARRAY(SELECT DISTINCT unnest(public.catalog_subjects.classes || EXCLUDED.classes)),
      school_levels = ARRAY(SELECT DISTINCT unnest(public.catalog_subjects.school_levels || EXCLUDED.school_levels)),
      is_active = true, updated_at = timezone('utc'::text, now())
    RETURNING id INTO v_subject_id;

    UPDATE public.catalog_subject_requests
    SET status = 'approved', reviewed_by = auth.uid(), review_note = v_clean_note, approved_subject_id = v_subject_id, updated_at = timezone('utc'::text, now())
    WHERE id = p_request_id;

    UPDATE public.teacher_courses
    SET subject_id = v_subject_id,
        matiere_nom = v_name,
        pending_subject_request_id = NULL,
        is_published = true,
        updated_at = timezone('utc'::text, now())
    WHERE pending_subject_request_id = p_request_id;
    GET DIAGNOSTICS v_published_courses = ROW_COUNT;

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (v_req.requester_id, auth.uid(), 'subject_request_approved', 'Matière validée !',
      'La matière « ' || v_name || ' » a été ajoutée au catalogue public (' || array_to_string(v_classes, ', ') || ').'
      || CASE WHEN v_published_courses > 0 THEN ' ' || v_published_courses || ' cours en attente publié(s) automatiquement.' ELSE '' END,
      v_subject_id);
  ELSE
    UPDATE public.catalog_subject_requests
    SET status = 'rejected', reviewed_by = auth.uid(), review_note = v_clean_note, updated_at = timezone('utc'::text, now())
    WHERE id = p_request_id;

    UPDATE public.teacher_courses
    SET pending_subject_request_id = NULL,
        is_published = false,
        updated_at = timezone('utc'::text, now())
    WHERE pending_subject_request_id = p_request_id;

    INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
    VALUES (v_req.requester_id, auth.uid(), 'subject_request_rejected', 'Proposition de matière refusée',
      COALESCE(CASE WHEN v_clean_note IS NOT NULL THEN 'La matière « ' || v_req.subject_name || ' » n''a pas été retenue. Motif : ' || v_clean_note END,
        'La matière « ' || v_req.subject_name || ' » n''a pas été retenue pour le moment.'), p_request_id);
  END IF;

  RETURN jsonb_build_object('request_id', p_request_id, 'approved', p_approve, 'subject_id', v_subject_id, 'published_courses', v_published_courses);
END; $function$;
