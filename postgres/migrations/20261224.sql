\set ON_ERROR_STOP on

-- Repair League event dates, misfiled decks, orphaned standings, and inflated
-- player counts caused by cross-event League merges in MTGOBot (issue #2).
--
-- Between 2026-08-14 (incremental League merges) and 2026-12-24, intermittent
-- mtgo.com responses returning a stale site_name caused League payloads to
-- merge into older existing event IDs. That produced four classes of drift on
-- 2026-08-01+ negative-ID League rows:
--   1. Overwritten Events.date values on older League IDs.
--   2. Decks from a newer publication filed under an older event_id (including
--      10 Pauper 2026-12-16 decks absorbed into Pauper 2026-11-19 before
--      Pauper 2026-12-16's own Events row was created).
--   3. Orphaned Standings rows upserted when all of a player's decks were
--      skipped by ON CONFLICT (id) DO NOTHING.
--   4. Inflated Events.players counts retained via monotonic GREATEST.
--
-- Consumer & replay safety:
--   - All mutations are strictly idempotent and guarded by target existence so
--     the migration is safe to apply on full replicas, bounded/monthly
--     snapshots (such as a pre-December baseline), or an already-repaired DB.
--   - Scoped strictly to MTGOBot-era League events (id < 0, kind = 'League',
--     date >= 2026-08-01) with persisted decks so archival pre-2026-08 League
--     records are never modified.

BEGIN;

-- 1. Restore League event dates overwritten via UpdateLeagueEventEntry.
UPDATE Events AS e
SET date = v.real_date
FROM (VALUES
  (-1028794784, 'Pioneer',  DATE '2026-09-01'),
  (-1392442961, 'Pioneer',  DATE '2026-09-02'),
  (-645914146,  'Pioneer',  DATE '2026-09-07'),
  (-1710929039, 'Standard', DATE '2026-10-01'),
  (-669266701,  'Pauper',   DATE '2026-10-02'),
  (-1034712729, 'Vintage',  DATE '2026-10-11'),
  (-983360500,  'Pauper',   DATE '2026-10-12'),
  (-952213767,  'Vintage',  DATE '2026-10-15'),
  (-1179492147, 'Standard', DATE '2026-10-21'),
  (-460551435,  'Legacy',   DATE '2026-11-13'),
  (-1543430646, 'Modern',   DATE '2026-11-17'),
  (-2040285823, 'Pauper',   DATE '2026-11-19'),
  (-819349002,  'Pioneer',  DATE '2026-12-02'),
  (-607940355,  'Vintage',  DATE '2026-12-17')
) AS v(id, format, real_date)
WHERE e.id = v.id
  AND e.kind = 'League'::EventType
  AND e.format = CAST(v.format AS FormatType)
  AND e.date <> v.real_date;

-- 2. Create Pauper League 2026-12-16 (-1673955655 =
--    StableNegativeId("event:mtgo-league:pauper-league-2026-12-1611345")) only
--    when its absorbed decks are actually present in -2040285823, so older
--    monthly snapshots without December 2026 data do not gain an empty event.
INSERT INTO Events (id, name, date, format, kind, rounds, players)
SELECT
  -1673955655,
  'Pauper League',
  DATE '2026-12-16',
  'Pauper'::FormatType,
  'League'::EventType,
  5,
  GREATEST(4, COUNT(DISTINCT lower(d.player))::int)
FROM Decks d
WHERE d.event_id = -2040285823
  AND d.id IN (
    38112349, 38115433, 38115534, 38116552, 38116605,
    38116892, 38117508, 38117785, 38118531, 38120037
  )
HAVING COUNT(*) > 0
ON CONFLICT (id) DO NOTHING;

-- 3. Move misfiled League decks back to their true event_id when the target
--    Events row is present in this database.
UPDATE Decks AS d
SET event_id = m.to_event_id
FROM (VALUES
  -- 31 Modern League 2026-08-21 decks misfiled into Modern League 2026-08-12
  (37375314, -1596722369, -1327406427),
  (37376320, -1596722369, -1327406427),
  (37390400, -1596722369, -1327406427),
  (37391676, -1596722369, -1327406427),
  (37394976, -1596722369, -1327406427),
  (37395109, -1596722369, -1327406427),
  (37395493, -1596722369, -1327406427),
  (37397325, -1596722369, -1327406427),
  (37398364, -1596722369, -1327406427),
  (37398440, -1596722369, -1327406427),
  (37398721, -1596722369, -1327406427),
  (37398723, -1596722369, -1327406427),
  (37398889, -1596722369, -1327406427),
  (37398955, -1596722369, -1327406427),
  (37399600, -1596722369, -1327406427),
  (37399707, -1596722369, -1327406427),
  (37399721, -1596722369, -1327406427),
  (37399931, -1596722369, -1327406427),
  (37399956, -1596722369, -1327406427),
  (37399975, -1596722369, -1327406427),
  (37400355, -1596722369, -1327406427),
  (37400541, -1596722369, -1327406427),
  (37400704, -1596722369, -1327406427),
  (37400884, -1596722369, -1327406427),
  (37400996, -1596722369, -1327406427),
  (37401049, -1596722369, -1327406427),
  (37401220, -1596722369, -1327406427),
  (37401251, -1596722369, -1327406427),
  (37401514, -1596722369, -1327406427),
  (37401939, -1596722369, -1327406427),
  (37402523, -1596722369, -1327406427),

  -- 3 Standard League 2026-10-22 decks misfiled into Standard League 2026-10-01
  (37830289, -1710929039, -1261094346),
  (37831205, -1710929039, -1261094346),
  (37831503, -1710929039, -1261094346),

  -- 4 Pauper League 2026-10-25 decks misfiled into Pauper League 2026-10-11
  (37842322, -1690213137, -1069335330),
  (37846457, -1690213137, -1069335330),
  (37847206, -1690213137, -1069335330),
  (37848298, -1690213137, -1069335330),

  -- 10 Pauper League 2026-12-16 decks misfiled into Pauper League 2026-11-19
  (38112349, -2040285823, -1673955655),
  (38115433, -2040285823, -1673955655),
  (38115534, -2040285823, -1673955655),
  (38116552, -2040285823, -1673955655),
  (38116605, -2040285823, -1673955655),
  (38116892, -2040285823, -1673955655),
  (38117508, -2040285823, -1673955655),
  (38117785, -2040285823, -1673955655),
  (38118531, -2040285823, -1673955655),
  (38120037, -2040285823, -1673955655)
) AS m(deck_id, from_event_id, to_event_id)
WHERE d.id = m.deck_id
  AND d.event_id = m.from_event_id
  AND EXISTS (
    SELECT 1
    FROM Events e
    WHERE e.id = m.to_event_id
  );

-- 4. Ensure every player with a deck on the destination events has a standing.
INSERT INTO Standings (event_id, rank, player, record, points, omwp, gwp, owp)
SELECT DISTINCT ON (d.event_id, lower(d.player))
  d.event_id,
  NULL,
  d.player,
  '5-0-0'::RecordType,
  NULL,
  NULL,
  NULL,
  NULL
FROM Decks d
WHERE d.event_id IN (-1327406427, -1261094346, -1069335330, -1673955655)
  AND NOT EXISTS (
    SELECT 1
    FROM Standings s
    WHERE s.event_id = d.event_id
      AND lower(s.player) = lower(d.player)
  )
ORDER BY d.event_id, lower(d.player), d.id
ON CONFLICT (event_id, player) DO NOTHING;

-- 5. Remove orphaned League standings on 2026-08-01+ events that have decks.
DELETE FROM Standings s
USING Events e
WHERE e.id = s.event_id
  AND e.id < 0
  AND e.kind = 'League'::EventType
  AND e.date >= DATE '2026-08-01'
  AND EXISTS (
    SELECT 1
    FROM Decks d0
    WHERE d0.event_id = e.id
  )
  AND NOT EXISTS (
    SELECT 1
    FROM Decks d
    WHERE d.event_id = s.event_id
      AND lower(d.player) = lower(s.player)
  );

-- 6. Recompute Events.players from persisted distinct deck players (floored at 4).
UPDATE Events e
SET players = expected.player_count
FROM (
  SELECT
    e2.id,
    GREATEST(
      4,
      (
        SELECT COUNT(DISTINCT lower(d.player))::int
        FROM Decks d
        WHERE d.event_id = e2.id
      )
    ) AS player_count
  FROM Events e2
  WHERE e2.id < 0
    AND e2.kind = 'League'::EventType
    AND e2.date >= DATE '2026-08-01'
    AND EXISTS (
      SELECT 1
      FROM Decks d0
      WHERE d0.event_id = e2.id
    )
) AS expected
WHERE e.id = expected.id
  AND e.players IS DISTINCT FROM expected.player_count;

-- 7. Verify post-migration consistency before committing.
DO $$
DECLARE
  orphan_standings INTEGER;
  player_mismatches INTEGER;
BEGIN
  SELECT COUNT(*)
  INTO orphan_standings
  FROM Standings s
  INNER JOIN Events e ON e.id = s.event_id
  WHERE e.id < 0
    AND e.kind = 'League'::EventType
    AND e.date >= DATE '2026-08-01'
    AND EXISTS (
      SELECT 1
      FROM Decks d0
      WHERE d0.event_id = e.id
    )
    AND NOT EXISTS (
      SELECT 1
      FROM Decks d
      WHERE d.event_id = s.event_id
        AND lower(d.player) = lower(s.player)
    );

  IF orphan_standings <> 0 THEN
    RAISE EXCEPTION 'League repair validation failed: % orphaned standing(s) remain',
      orphan_standings;
  END IF;

  SELECT COUNT(*)
  INTO player_mismatches
  FROM Events e
  WHERE e.id < 0
    AND e.kind = 'League'::EventType
    AND e.date >= DATE '2026-08-01'
    AND EXISTS (
      SELECT 1
      FROM Decks d0
      WHERE d0.event_id = e.id
    )
    AND e.players IS DISTINCT FROM GREATEST(
      4,
      (
        SELECT COUNT(DISTINCT lower(d.player))::int
        FROM Decks d
        WHERE d.event_id = e.id
      )
    );

  IF player_mismatches <> 0 THEN
    RAISE EXCEPTION 'League repair validation failed: % player count mismatch(es) remain',
      player_mismatches;
  END IF;
END
$$;

COMMIT;
