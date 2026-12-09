-- ==============================================================================
-- 1. CORRECTION ACCUSÉ DE RÉCEPTION SUR direct_messages
-- (delivered_at reste NULL à l'envoi -> 1 trait ✓ ; passé à now() à la réception -> 2 traits ✓✓)
-- ==============================================================================
ALTER TABLE public.direct_messages
    ALTER COLUMN delivered_at DROP DEFAULT;

-- ==============================================================================
-- 2. AVIS & SATISFACTION UTILISATEURS (app_feedback)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.app_feedback (
    id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    rating       INTEGER     NOT NULL CHECK (rating BETWEEN 1 AND 5),
    category     TEXT        NOT NULL DEFAULT 'general'
                             CHECK (category IN ('general', 'ui_ux', 'feature', 'bug', 'performance')),
    comment      TEXT        NOT NULL DEFAULT '',
    app_platform TEXT        NOT NULL DEFAULT '',
    status       TEXT        NOT NULL DEFAULT 'new'
                             CHECK (status IN ('new', 'reviewed', 'planned', 'resolved')),
    admin_note   TEXT,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_app_feedback_created
    ON public.app_feedback(created_at DESC);

ALTER TABLE public.app_feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Utilisateur envoie son avis" ON public.app_feedback;
CREATE POLICY "Utilisateur envoie son avis"
    ON public.app_feedback FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Utilisateur lit ses propres avis" ON public.app_feedback;
CREATE POLICY "Utilisateur lit ses propres avis"
    ON public.app_feedback FOR SELECT
    TO authenticated
    USING (
        auth.uid() = user_id
        OR EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid() AND p.role = 'admin'
        )
    );

DROP POLICY IF EXISTS "Admin met à jour les avis" ON public.app_feedback;
CREATE POLICY "Admin met à jour les avis"
    ON public.app_feedback FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid() AND p.role = 'admin'
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE p.id = auth.uid() AND p.role = 'admin'
        )
    );
