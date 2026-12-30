-- Migration: Internal Course Sharing (Student <-> Student & Student -> Teacher)
-- Safe, idempotent migration for project qfthojymggrpdxfhhzii.

-- 1. Expand notifications_type_check to allow 'course_shared'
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
    'course_shared'::text
  ]));

-- 2. shared_courses table & RLS
CREATE TABLE IF NOT EXISTS public.shared_courses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  source_matiere_id text NOT NULL,
  course_title text NOT NULL,
  course_description text NOT NULL DEFAULT '',
  course_json text NOT NULL,
  note text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status = ANY (ARRAY['pending'::text, 'imported'::text, 'declined'::text])),
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT shared_courses_not_self CHECK (sender_id <> recipient_id)
);

CREATE INDEX IF NOT EXISTS idx_shared_courses_recipient_created
  ON public.shared_courses(recipient_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_shared_courses_sender_created
  ON public.shared_courses(sender_id, created_at DESC);

ALTER TABLE public.shared_courses ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "shared_courses_select_own" ON public.shared_courses;
CREATE POLICY "shared_courses_select_own"
  ON public.shared_courses
  FOR SELECT
  TO authenticated
  USING (
    (SELECT auth.uid()) = sender_id
    OR (SELECT auth.uid()) = recipient_id
    OR public.is_admin()
  );

DROP POLICY IF EXISTS "shared_courses_insert_sender" ON public.shared_courses;
CREATE POLICY "shared_courses_insert_sender"
  ON public.shared_courses
  FOR INSERT
  TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = sender_id
    AND sender_id <> recipient_id
  );

DROP POLICY IF EXISTS "shared_courses_update_parties" ON public.shared_courses;
CREATE POLICY "shared_courses_update_parties"
  ON public.shared_courses
  FOR UPDATE
  TO authenticated
  USING (
    (SELECT auth.uid()) = recipient_id
    OR (SELECT auth.uid()) = sender_id
    OR public.is_admin()
  )
  WITH CHECK (
    (SELECT auth.uid()) = recipient_id
    OR (SELECT auth.uid()) = sender_id
    OR public.is_admin()
  );

DROP POLICY IF EXISTS "shared_courses_delete_parties" ON public.shared_courses;
CREATE POLICY "shared_courses_delete_parties"
  ON public.shared_courses
  FOR DELETE
  TO authenticated
  USING (
    (SELECT auth.uid()) = recipient_id
    OR (SELECT auth.uid()) = sender_id
    OR public.is_admin()
  );

-- 3. Trigger: notify recipient when a course is shared
CREATE OR REPLACE FUNCTION public.notify_shared_course_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender_name text;
BEGIN
  SELECT username INTO v_sender_name
  FROM public.profiles
  WHERE id = NEW.sender_id;

  INSERT INTO public.notifications (user_id, actor_id, type, title, body, target_id)
  VALUES (
    NEW.recipient_id,
    NEW.sender_id,
    'course_shared',
    'Cours partagé avec vous',
    COALESCE(NULLIF(v_sender_name, ''), 'Un membre') || ' vous a partagé le cours « ' || NEW.course_title || ' ».',
    NEW.id
  );
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_shared_course_insert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notify_shared_course_insert ON public.shared_courses;
CREATE TRIGGER trg_notify_shared_course_insert
  AFTER INSERT ON public.shared_courses
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_shared_course_insert();

-- 4. Recipient search RPC (friends first, then teachers, then verified, then username)
CREATE OR REPLACE FUNCTION public.search_share_recipients(
  p_query text DEFAULT '',
  p_role_filter text DEFAULT 'all'
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    jsonb_agg(row_to_json(sub)::jsonb),
    '[]'::jsonb
  )
  FROM (
    SELECT
      pp.id,
      COALESCE(pp.username, 'Membre') AS username,
      pp.avatar_url,
      pp.role,
      pp.school_level,
      COALESCE(pp.is_verified, false) AS is_verified,
      EXISTS (
        SELECT 1
        FROM public.friendships f
        WHERE f.status = 'accepted'
          AND (
            (f.requester_id = (SELECT auth.uid()) AND f.addressee_id = pp.id)
            OR (f.addressee_id = (SELECT auth.uid()) AND f.requester_id = pp.id)
          )
      ) AS is_friend
    FROM public.profiles_public pp
    WHERE (SELECT auth.uid()) IS NOT NULL
      AND pp.id <> (SELECT auth.uid())
      AND pp.role IN ('student', 'teacher', 'admin')
      AND (
        p_role_filter = 'all'
        OR (p_role_filter = 'teacher' AND pp.role IN ('teacher', 'admin'))
        OR (p_role_filter = 'student' AND pp.role = 'student')
      )
      AND (
        trim(COALESCE(p_query, '')) = ''
        OR COALESCE(pp.username, '') ILIKE '%' || trim(p_query) || '%'
      )
    ORDER BY
      is_friend DESC,
      (pp.role IN ('teacher', 'admin')) DESC,
      COALESCE(pp.is_verified, false) DESC,
      lower(COALESCE(pp.username, '')) ASC
    LIMIT 30
  ) sub;
$$;

REVOKE ALL ON FUNCTION public.search_share_recipients(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_share_recipients(text, text) TO authenticated;
