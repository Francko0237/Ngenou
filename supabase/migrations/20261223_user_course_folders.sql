-- Stockage cloud des dossiers de cours et des cours intégrés masqués par utilisateur
CREATE TABLE IF NOT EXISTS public.user_course_folders (
    user_id            UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    folders            JSONB       NOT NULL DEFAULT '[]'::jsonb,
    hidden_builtin_ids TEXT[]      NOT NULL DEFAULT '{}'::text[],
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

ALTER TABLE public.user_course_folders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Lire ses dossiers de cours" ON public.user_course_folders;
CREATE POLICY "Lire ses dossiers de cours"
    ON public.user_course_folders FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Créer ses dossiers de cours" ON public.user_course_folders;
CREATE POLICY "Créer ses dossiers de cours"
    ON public.user_course_folders FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Mettre à jour ses dossiers de cours" ON public.user_course_folders;
CREATE POLICY "Mettre à jour ses dossiers de cours"
    ON public.user_course_folders FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Supprimer ses dossiers de cours" ON public.user_course_folders;
CREATE POLICY "Supprimer ses dossiers de cours"
    ON public.user_course_folders FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);
