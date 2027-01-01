-- Migration: Jeux éducatifs téléchargeables & base prête pour le classement mondial
-- Aucun plafond journalier sur les points : contrôle de cohérence uniquement par partie.
-- Date: 2027-01-01

-- 1. Historique des parties jouées
CREATE TABLE IF NOT EXISTS public.game_scores (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  game_id text NOT NULL CHECK (char_length(game_id) BETWEEN 2 AND 64),
  engine text NOT NULL CHECK (engine IN ('snake_math', 'game_2048', 'wordle')),
  level_rank integer NOT NULL CHECK (level_rank BETWEEN 1 AND 4),
  score integer NOT NULL CHECK (score >= 0 AND score <= 1000000),
  points_earned integer NOT NULL CHECK (points_earned >= 0 AND points_earned <= 5000),
  duration_seconds integer NOT NULL CHECK (duration_seconds >= 0 AND duration_seconds <= 14400),
  won boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

CREATE INDEX IF NOT EXISTS idx_game_scores_user_created
  ON public.game_scores (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_game_scores_game_best
  ON public.game_scores (game_id, score DESC);

-- 2. Totaux agrégés par joueur (prêt pour le futur classement mondial)
CREATE TABLE IF NOT EXISTS public.game_leaderboard_stats (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  total_points bigint NOT NULL DEFAULT 0 CHECK (total_points >= 0),
  games_played integer NOT NULL DEFAULT 0 CHECK (games_played >= 0),
  games_won integer NOT NULL DEFAULT 0 CHECK (games_won >= 0),
  best_score integer NOT NULL DEFAULT 0 CHECK (best_score >= 0),
  updated_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

CREATE INDEX IF NOT EXISTS idx_game_leaderboard_total_points
  ON public.game_leaderboard_stats (total_points DESC, updated_at ASC);

-- 3. RLS strict
ALTER TABLE public.game_scores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_leaderboard_stats ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "game_scores_select_own" ON public.game_scores;
CREATE POLICY "game_scores_select_own"
  ON public.game_scores
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "game_scores_insert_own" ON public.game_scores;
CREATE POLICY "game_scores_insert_own"
  ON public.game_scores
  FOR INSERT
  TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

-- Lecture du classement mondial agrégé ouverte aux utilisateurs connectés
DROP POLICY IF EXISTS "game_leaderboard_select_auth" ON public.game_leaderboard_stats;
CREATE POLICY "game_leaderboard_select_auth"
  ON public.game_leaderboard_stats
  FOR SELECT
  TO authenticated
  USING (true);

-- 4. RPC sécurisée sans plafond journalier (anti-triche basique par partie)
CREATE OR REPLACE FUNCTION public.record_game_score(
  p_game_id text,
  p_engine text,
  p_level_rank integer,
  p_score integer,
  p_points_earned integer,
  p_duration_seconds integer,
  p_won boolean DEFAULT false
)
RETURNS public.game_leaderboard_stats
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_points integer;
  v_score integer;
  v_duration integer;
  v_rank integer;
  v_stats public.game_leaderboard_stats;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentification requise';
  END IF;

  IF p_engine NOT IN ('snake_math', 'game_2048', 'wordle') THEN
    RAISE EXCEPTION 'Moteur de jeu invalide';
  END IF;

  v_rank := GREATEST(1, LEAST(4, COALESCE(p_level_rank, 1)));
  v_score := GREATEST(0, LEAST(1000000, COALESCE(p_score, 0)));
  v_duration := GREATEST(0, LEAST(14400, COALESCE(p_duration_seconds, 0)));
  -- Aucun plafond journalier : chaque partie compte pour le classement mondial.
  -- Seul un garde-fou par partie (max 5000 pts) bloque les payloads corrompus.
  v_points := GREATEST(0, LEAST(5000, COALESCE(p_points_earned, 0)));

  INSERT INTO public.game_scores (
    user_id, game_id, engine, level_rank, score, points_earned, duration_seconds, won
  ) VALUES (
    v_uid, left(btrim(p_game_id), 64), p_engine, v_rank, v_score, v_points, v_duration, COALESCE(p_won, false)
  );

  INSERT INTO public.game_leaderboard_stats (
    user_id, total_points, games_played, games_won, best_score, updated_at
  ) VALUES (
    v_uid,
    v_points,
    1,
    CASE WHEN COALESCE(p_won, false) THEN 1 ELSE 0 END,
    v_score,
    timezone('utc', now())
  )
  ON CONFLICT (user_id) DO UPDATE SET
    total_points = public.game_leaderboard_stats.total_points + v_points,
    games_played = public.game_leaderboard_stats.games_played + 1,
    games_won = public.game_leaderboard_stats.games_won + CASE WHEN COALESCE(p_won, false) THEN 1 ELSE 0 END,
    best_score = GREATEST(public.game_leaderboard_stats.best_score, v_score),
    updated_at = timezone('utc', now())
  RETURNING * INTO v_stats;

  RETURN v_stats;
END;
$$;

REVOKE ALL ON FUNCTION public.record_game_score(text, text, integer, integer, integer, integer, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_game_score(text, text, integer, integer, integer, integer, boolean) TO authenticated;
