-- Migration: Notifications persistantes de mise à jour (app_update) pour tous les utilisateurs
-- Date: 2026-12-31

-- 1. Autoriser les types 'app_update' et 'new_release' dans public.notifications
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
    'subject_request_rejected'::text,
    'app_update'::text,
    'new_release'::text
  ]));

-- 2. Index unique partiel anti-doublon (1 notification persistante par utilisateur et par release)
CREATE UNIQUE INDEX IF NOT EXISTS idx_notifications_app_update_unique
  ON public.notifications (user_id, target_id)
  WHERE type = 'app_update' AND target_id IS NOT NULL;

-- 3. Fonction trigger SECURITY DEFINER (search_path figé, non appelable via RPC)
CREATE OR REPLACE FUNCTION public.notify_users_on_app_release_published()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.is_published = true AND (TG_OP = 'INSERT' OR COALESCE(OLD.is_published, false) = false) THEN
    INSERT INTO public.notifications (
      user_id,
      actor_id,
      type,
      title,
      body,
      target_id,
      is_read,
      created_at
    )
    SELECT
      u.id,
      NULL,
      'app_update',
      'Nouvelle version ' || NEW.version_name || ' disponible',
      COALESCE(
        NULLIF(btrim(NEW.title), ''),
        'Découvrez les nouveautés de Ngenou ' || NEW.version_name
      ),
      NEW.id,
      false,
      COALESCE(NEW.published_at, timezone('utc', now()))
    FROM auth.users u
    ON CONFLICT (user_id, target_id)
      WHERE type = 'app_update' AND target_id IS NOT NULL
      DO NOTHING;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_users_on_app_release_published() FROM PUBLIC, anon, authenticated;

-- 4. Déclencheur automatique à la publication d'une nouvelle version
DROP TRIGGER IF EXISTS trg_app_releases_notify_users ON public.app_releases;

CREATE TRIGGER trg_app_releases_notify_users
  AFTER INSERT OR UPDATE OF is_published ON public.app_releases
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_users_on_app_release_published();

-- 5. Backfill pour la dernière version actuellement publiée chez tous les utilisateurs existants
INSERT INTO public.notifications (
  user_id,
  actor_id,
  type,
  title,
  body,
  target_id,
  is_read,
  created_at
)
SELECT
  u.id,
  NULL,
  'app_update',
  'Nouvelle version ' || r.version_name || ' disponible',
  COALESCE(
    NULLIF(btrim(r.title), ''),
    'Découvrez les nouveautés de Ngenou ' || r.version_name
  ),
  r.id,
  false,
  COALESCE(r.published_at, timezone('utc', now()))
FROM auth.users u
CROSS JOIN (
  SELECT id, version_name, title, published_at
  FROM public.app_releases
  WHERE is_published = true
  ORDER BY version_code DESC
  LIMIT 1
) r
ON CONFLICT (user_id, target_id)
  WHERE type = 'app_update' AND target_id IS NOT NULL
  DO NOTHING;
