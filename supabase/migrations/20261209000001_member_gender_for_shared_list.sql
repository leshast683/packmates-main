-- A shared trip's packing list unions the male and female item sets,
-- because the client had no way to know who was actually on the trip:
-- get_trip_member_profiles returned name, avatar and role only. On an
-- all-male trip that meant a Dress and a Makeup Bag on the list, which is
-- what prompted this.
--
-- Returning gender lets the client union only the genders actually
-- present. It's the same trust boundary as the name and avatar this
-- function already returns: readable only by someone who is themselves a
-- member of the trip (the is_trip_member guard below is unchanged), and
-- only for people they are actively travelling with.
--
-- Clients treat the column as optional and fall back to the old union
-- when it's absent or null, so an un-migrated project keeps working and a
-- member who never set a gender doesn't silently narrow anyone's list.
-- DROP first, not CREATE OR REPLACE: adding a column to RETURNS TABLE is
-- a return-type change, and Postgres rejects that with "cannot change
-- return type of existing function". Nothing holds a dependency on this
-- function (clients call it over PostgREST), so dropping is safe.
DROP FUNCTION IF EXISTS get_trip_member_profiles(TEXT);

CREATE FUNCTION get_trip_member_profiles(p_trip_id TEXT)
RETURNS TABLE (user_id UUID, name TEXT, avatar TEXT, role TEXT, gender TEXT)
LANGUAGE sql SECURITY DEFINER STABLE
AS $$
  SELECT p.id, p.name, p.avatar, tm.role, p.gender
  FROM trip_members tm
  JOIN profiles p ON p.id = tm.user_id
  WHERE tm.trip_id = p_trip_id
    AND is_trip_member(p_trip_id) -- caller must themselves be a member
  ORDER BY tm.role = 'owner' DESC, tm.joined_at ASC;
$$;

ALTER FUNCTION get_trip_member_profiles(TEXT) SET search_path = public;
