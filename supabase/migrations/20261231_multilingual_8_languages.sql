-- Expand supported languages to 8 global locales: fr, en, es, de, ar, hi, pt, zh

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_preferred_language_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_preferred_language_check
  CHECK (
    preferred_language = ANY (
      ARRAY['fr'::text, 'en'::text, 'es'::text, 'de'::text, 'ar'::text, 'hi'::text, 'pt'::text, 'zh'::text]
    )
  );

ALTER TABLE public.site_analytics_events
  DROP CONSTRAINT IF EXISTS site_analytics_events_lang_check;

ALTER TABLE public.site_analytics_events
  ADD CONSTRAINT site_analytics_events_lang_check
  CHECK (
    lang IS NULL
    OR lang = ANY (
      ARRAY['fr'::text, 'en'::text, 'es'::text, 'de'::text, 'ar'::text, 'hi'::text, 'pt'::text, 'zh'::text]
    )
  );
