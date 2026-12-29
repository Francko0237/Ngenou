-- Statistiques d'audience et de téléchargements pour Ngenou Web (/admin -> Statistiques)

CREATE TABLE IF NOT EXISTS public.site_analytics_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  created_at timestamptz NOT NULL DEFAULT now(),
  event_type text NOT NULL CHECK (event_type IN ('page_view', 'download')),
  path text NOT NULL DEFAULT '/' CHECK (char_length(path) BETWEEN 1 AND 120),
  platform text CHECK (platform IS NULL OR platform IN ('android', 'windows', 'linux')),
  version_name text CHECK (version_name IS NULL OR char_length(version_name) <= 32),
  download_source text CHECK (download_source IS NULL OR download_source IN ('cloudflare-r2', 'github-fallback', 'github-direct')),
  lang text CHECK (lang IS NULL OR lang IN ('fr', 'en')),
  device_type text CHECK (device_type IS NULL OR device_type IN ('mobile', 'tablet', 'desktop')),
  country text CHECK (country IS NULL OR char_length(country) <= 8),
  referrer_host text CHECK (referrer_host IS NULL OR char_length(referrer_host) <= 120),
  visitor_id text CHECK (visitor_id IS NULL OR char_length(visitor_id) <= 64)
);

CREATE INDEX IF NOT EXISTS idx_site_analytics_created_at
  ON public.site_analytics_events (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_site_analytics_type_created
  ON public.site_analytics_events (event_type, created_at DESC);

ALTER TABLE public.site_analytics_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin lit les stats du site" ON public.site_analytics_events;
CREATE POLICY "Admin lit les stats du site"
  ON public.site_analytics_events
  FOR SELECT
  TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS "Insertion publique stats site" ON public.site_analytics_events;
CREATE POLICY "Insertion publique stats site"
  ON public.site_analytics_events
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    event_type IN ('page_view', 'download')
    AND char_length(path) BETWEEN 1 AND 120
    AND path NOT LIKE '/admin%'
  );

GRANT INSERT ON TABLE public.site_analytics_events TO anon, authenticated;
GRANT SELECT ON TABLE public.site_analytics_events TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.site_analytics_events_id_seq TO anon, authenticated;

-- RPC réservée aux administrateurs pour agréger les statistiques du site et de l'écosystème.
CREATE OR REPLACE FUNCTION public.get_admin_site_stats(p_days integer DEFAULT 30)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_days integer;
  v_since timestamptz;
  v_today timestamptz;
  v_result jsonb;
BEGIN
  IF NOT (
    public.is_admin()
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = 'admin'
    )
  ) THEN
    RAISE EXCEPTION 'Accès refusé';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 30), 365));
  v_today := date_trunc('day', now());
  v_since := now() - make_interval(days => v_days);

  SELECT jsonb_build_object(
    'days', v_days,
    'website', jsonb_build_object(
      'views_today', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'page_view' AND created_at >= v_today
      ),
      'views_period', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'page_view' AND created_at >= v_since
      ),
      'views_total', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'page_view'
      ),
      'unique_visitors_today', (
        SELECT count(DISTINCT visitor_id) FROM public.site_analytics_events
        WHERE event_type = 'page_view' AND visitor_id IS NOT NULL AND created_at >= v_today
      ),
      'unique_visitors_period', (
        SELECT count(DISTINCT visitor_id) FROM public.site_analytics_events
        WHERE event_type = 'page_view' AND visitor_id IS NOT NULL AND created_at >= v_since
      ),
      'downloads_today', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'download' AND created_at >= v_today
      ),
      'downloads_period', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'download' AND created_at >= v_since
      ),
      'downloads_total', (
        SELECT count(*) FROM public.site_analytics_events
        WHERE event_type = 'download'
      ),
      'downloads_by_platform', jsonb_build_object(
        'android', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'android' AND created_at >= v_since
        ),
        'windows', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'windows' AND created_at >= v_since
        ),
        'linux', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'linux' AND created_at >= v_since
        )
      ),
      'downloads_by_platform_total', jsonb_build_object(
        'android', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'android'
        ),
        'windows', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'windows'
        ),
        'linux', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'download' AND platform = 'linux'
        )
      ),
      'daily_series', (
        SELECT COALESCE(jsonb_agg(
          jsonb_build_object(
            'day', to_char(d.day, 'YYYY-MM-DD'),
            'views', COALESCE(ev.views, 0),
            'downloads', COALESCE(ev.downloads, 0)
          ) ORDER BY d.day
        ), '[]'::jsonb)
        FROM generate_series(v_today - interval '13 days', v_today, interval '1 day') AS d(day)
        LEFT JOIN (
          SELECT
            date_trunc('day', created_at) AS day,
            count(*) FILTER (WHERE event_type = 'page_view') AS views,
            count(*) FILTER (WHERE event_type = 'download') AS downloads
          FROM public.site_analytics_events
          WHERE created_at >= v_today - interval '13 days'
          GROUP BY 1
        ) ev ON ev.day = d.day
      ),
      'top_pages', (
        SELECT COALESCE(jsonb_agg(
          jsonb_build_object('name', t.path, 'count', t.cnt)
        ), '[]'::jsonb)
        FROM (
          SELECT path, count(*) AS cnt
          FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND created_at >= v_since
          GROUP BY path
          ORDER BY cnt DESC, path ASC
          LIMIT 6
        ) t
      ),
      'languages', jsonb_build_object(
        'fr', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND lang = 'fr' AND created_at >= v_since
        ),
        'en', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND lang = 'en' AND created_at >= v_since
        )
      ),
      'devices', jsonb_build_object(
        'mobile', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND device_type = 'mobile' AND created_at >= v_since
        ),
        'tablet', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND device_type = 'tablet' AND created_at >= v_since
        ),
        'desktop', (
          SELECT count(*) FROM public.site_analytics_events
          WHERE event_type = 'page_view' AND device_type = 'desktop' AND created_at >= v_since
        )
      ),
      'top_countries', (
        SELECT COALESCE(jsonb_agg(
          jsonb_build_object('name', t.country, 'count', t.cnt)
        ), '[]'::jsonb)
        FROM (
          SELECT country, count(*) AS cnt
          FROM public.site_analytics_events
          WHERE country IS NOT NULL AND country <> '' AND created_at >= v_since
          GROUP BY country
          ORDER BY cnt DESC, country ASC
          LIMIT 6
        ) t
      ),
      'top_referrers', (
        SELECT COALESCE(jsonb_agg(
          jsonb_build_object('name', t.referrer_host, 'count', t.cnt)
        ), '[]'::jsonb)
        FROM (
          SELECT referrer_host, count(*) AS cnt
          FROM public.site_analytics_events
          WHERE referrer_host IS NOT NULL AND referrer_host <> '' AND created_at >= v_since
          GROUP BY referrer_host
          ORDER BY cnt DESC, referrer_host ASC
          LIMIT 6
        ) t
      )
    ),
    'ecosystem', jsonb_build_object(
      'total_users', (SELECT count(*) FROM public.profiles),
      'new_users_period', (
        SELECT count(*) FROM public.profiles WHERE created_at >= v_since
      ),
      'total_releases', (SELECT count(*) FROM public.app_releases),
      'published_releases', (
        SELECT count(*) FROM public.app_releases WHERE is_published = true
      ),
      'total_reviews', (SELECT count(*) FROM public.app_feedback),
      'visible_reviews', (
        SELECT count(*) FROM public.app_feedback WHERE is_visible = true
      ),
      'avg_rating', (
        SELECT COALESCE(round(avg(rating)::numeric, 1), 0)
        FROM public.app_feedback
      ),
      'total_groups', (SELECT count(*) FROM public.groups),
      'total_posts', (SELECT count(*) FROM public.posts),
      'total_courses', (SELECT count(*) FROM public.teacher_courses)
    )
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_site_stats(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_admin_site_stats(integer) TO authenticated;
