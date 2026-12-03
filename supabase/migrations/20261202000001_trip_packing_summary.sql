-- packing_state's RLS (migrations 0004/0006/0009) deliberately restricts
-- each row to `auth.uid() = user_id` — a trip member can write their own
-- packing progress but can never SELECT anyone else's row directly, even
-- for a trip they're genuinely a member of. That's correct for ad hoc
-- client queries, but it means a member who opens the packing list after
-- being offline has no way to see what trip-mates already packed while
-- they were away — only a live postgres_changes event received while both
-- happen to be online at the same moment ever reaches them (see
-- packing-list.js's initRealtimeCollab()). Two or three people sharing a
-- trip essentially never pack at the exact same moment, so that live-only
-- path alone doesn't deliver on "see the packing list together."
--
-- A SECURITY DEFINER RPC, same trust model as get_trip_member_profiles()/
-- get_my_packmates(), is the established way to cross that boundary
-- safely: it checks membership itself instead of relying on the caller's
-- own row-level grant, and only ever returns item_state (packed/qty) —
-- never dismissed/custom_items, which stay personal list-curation choices
-- and were never merged across members by the realtime path either.
CREATE OR REPLACE FUNCTION get_trip_packing_states(p_trip_id TEXT)
RETURNS TABLE (user_id UUID, item_state JSONB)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT is_trip_member(p_trip_id) THEN
    RAISE EXCEPTION 'Not a member of this trip';
  END IF;

  RETURN QUERY
  SELECT ps.user_id, ps.item_state
  FROM packing_state ps
  WHERE ps.trip_id = p_trip_id;
END;
$$;
