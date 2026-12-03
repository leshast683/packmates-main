-- Two problems with get_discoverable_travelers() (last touched in
-- 20261128000001_discoverable_travelers_richer_stats.sql):
--
-- 1. `ORDER BY p.created_at DESC LIMIT p_limit` is fully deterministic -
--    every viewer, every day, forever sees the exact same newest-N
--    discoverable users (until enough new people opt in to push someone
--    off the end). Community Travelers never actually refreshes.
--
-- 2. A blank display name fell back to a generic "Traveler" label on
--    the client (discover.html's _capName() default) rather than being
--    excluded - and nothing at all screened for an offensive name, so a
--    profile named e.g. "pussy" or "dick" could show up suggested to
--    other users verbatim.
--
-- Fixes both server-side (not client-side filtering, which a modified
-- client could just skip): a WHERE clause that requires a real,
-- non-empty name and rejects one matching a blocklist of common
-- English profanity/slurs (case-insensitive substring match - names are
-- short enough that a simple blocklist is the right tool here, same
-- class of lightweight moderation as a username filter on any app);
-- and an ORDER BY keyed off md5(user id || today's date) - a stable,
-- unpredictable order for any given day, that rotates to a different
-- stable order the next day, instead of plain insertion order.
CREATE OR REPLACE FUNCTION get_discoverable_travelers(p_limit INT DEFAULT 12)
RETURNS TABLE (
  user_id UUID,
  name TEXT,
  avatar TEXT,
  handle TEXT,
  bio TEXT,
  location TEXT,
  gender TEXT,
  favorite_activities TEXT[],
  member_since TIMESTAMPTZ,
  trip_count BIGINT,
  countries BIGINT,
  favorite_destinations TEXT[],
  items_packed BIGINT
)
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public
AS $$
  SELECT
    p.id, p.name, p.avatar, p.handle, p.bio, p.location, p.gender, p.favorite_activities, p.created_at,
    (SELECT COUNT(*) FROM trip_members tm WHERE tm.user_id = p.id) AS trip_count,
    (SELECT COUNT(DISTINCT t.data->>'destinationCountry')
       FROM trip_members tm JOIN trips t ON t.id = tm.trip_id
       WHERE tm.user_id = p.id AND COALESCE(t.data->>'destinationCountry', '') <> '') AS countries,
    (SELECT COALESCE(array_agg(dest), ARRAY[]::text[]) FROM (
       SELECT t.data->>'destination' AS dest
       FROM trip_members tm JOIN trips t ON t.id = tm.trip_id
       WHERE tm.user_id = p.id AND COALESCE(t.data->>'destination', '') <> ''
       GROUP BY t.data->>'destination'
       ORDER BY MAX(t.created_at) DESC
       LIMIT 8
     ) d) AS favorite_destinations,
    (SELECT COALESCE(SUM(
       (SELECT COUNT(*) FROM jsonb_each(ps.item_state) e WHERE (e.value->>'packed')::boolean IS TRUE)
     ), 0)
       FROM packing_state ps WHERE ps.user_id = p.id) AS items_packed
  FROM profiles p
  WHERE p.discoverable = TRUE
    AND p.id <> auth.uid()
    AND TRIM(COALESCE(p.name, '')) <> ''
    AND LOWER(p.name) !~ '(pussy|dick|cunt|fuck|fuk|shit|asshole|bitch|bastard|whore|slut|nigger|nigga|faggot|retard|cock|penis|vagina|rape|molest|nazi|hitler)'
  ORDER BY md5(p.id::text || to_char(CURRENT_DATE, 'YYYY-MM-DD'))
  LIMIT p_limit;
$$;
