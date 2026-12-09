-- ==============================================================================
-- ÉTAPE UX : LIKES SUR LES COMMENTAIRES (post_comment_likes)
-- Date: 2026-12-08
-- ==============================================================================

CREATE TABLE IF NOT EXISTS public.post_comment_likes (
    comment_id UUID        NOT NULL REFERENCES public.post_comments(id) ON DELETE CASCADE,
    user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    PRIMARY KEY (comment_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_post_comment_likes_comment
    ON public.post_comment_likes(comment_id);

ALTER TABLE public.post_comment_likes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lecture likes de commentaires" ON public.post_comment_likes;
CREATE POLICY "Lecture likes de commentaires"
    ON public.post_comment_likes FOR SELECT
    TO authenticated
    USING (NOT public.is_blocked_between(user_id));

DROP POLICY IF EXISTS "Liker un commentaire" ON public.post_comment_likes;
CREATE POLICY "Liker un commentaire"
    ON public.post_comment_likes FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Retirer son like de commentaire" ON public.post_comment_likes;
CREATE POLICY "Retirer son like de commentaire"
    ON public.post_comment_likes FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);
