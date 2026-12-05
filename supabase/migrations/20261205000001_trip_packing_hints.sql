-- AI packing hints: per-trip quantity adjustments and destination-specific
-- added items, produced by /api/packing-hints.
--
-- WHY A TABLE AND NOT trips.data
-- The obvious home for this is the trips row's `data` jsonb blob, which is
-- where every other per-trip field lives. It does not work. The native
-- client decodes that blob into a strict Codable `Trip` struct with no
-- catch-all for unknown keys, and TripRepository.saveTrip re-encodes the
-- WHOLE blob from that struct on save. HomeViewModel.backfillMissingTripImage()
-- calls saveTrip automatically whenever an owned trip has no imageUrl — on
-- dashboard load, with no user action. So a server-written trips.data.aiPacking
-- would be silently erased by a native user merely opening the home screen.
-- (This is not hypothetical: web stamps `_ownerId` into data the same way, and
-- native already drops it on every save.) A separate table is immune, and
-- matches how packing_state is kept out of the trip blob for the same reason.
--
-- WHY EVERY MEMBER READS ONE ROW
-- A shared trip must show every member the same quantities. Caching hints
-- per-client would reintroduce exactly the divergence behind the reported
-- "107 items vs 124 items" bug, where two members of one trip disagreed
-- because each resolved the list locally. One row, read by all members, makes
-- that impossible by construction.
CREATE TABLE IF NOT EXISTS trip_packing_hints (
  trip_id     TEXT PRIMARY KEY REFERENCES trips(id) ON DELETE CASCADE,
  payload     JSONB       NOT NULL,
  -- Hash of the inputs the hints were generated from (destination, country,
  -- dates, travelers, activities, weather tags) — see hintsInputsHash() in
  -- lib/packing-items.js. Compared against the trip's current inputs to tell
  -- "still valid" from "the trip was edited since". Deliberately not a
  -- time-based TTL: a 24h TTL keyed on destination is what leaves
  -- DestinationBriefService serving a brief for dates the user already changed.
  inputs_hash TEXT        NOT NULL,
  created_by  UUID        REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE trip_packing_hints ENABLE ROW LEVEL SECURITY;

-- Any member of the trip may read the hints. Reuses is_trip_member()
-- (20260709000001_trip_members.sql), the same check behind the trips SELECT
-- policy, so membership logic lives in exactly one place.
DROP POLICY IF EXISTS trip_packing_hints_read_as_member ON trip_packing_hints;
CREATE POLICY trip_packing_hints_read_as_member ON trip_packing_hints
  FOR SELECT USING (is_trip_member(trip_id));

-- No INSERT/UPDATE/DELETE policies, deliberately. With RLS enabled and no
-- write policy, no client token can write this table at all — writes happen
-- only in /api/packing-hints with the service-role key, after that endpoint
-- has verified the caller's JWT, confirmed trip membership, enforced the rate
-- limit and validated the model's output against the real item catalogue.
-- Same server-only model as api_rate_limits (20260927000007), which exists
-- because the previous client-writable design let a user reset their own
-- rate limit with a direct PATCH.

GRANT SELECT ON trip_packing_hints TO authenticated;
