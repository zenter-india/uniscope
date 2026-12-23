-- UNI-53: last three specializations in the DM/MCH degree list that were stored
-- twice under different names, once bare and once with the degree prefix.
-- Decision (same as the earlier prefix merge): keep the PREFIXED name that the
-- degree already uses. Neither spelling is an exact match of the other, so the
-- earlier migration did not catch them.
--
--   Thoracic Surgery                  -> MCh - Thoracic Surgery/Cardio Thoracic Surgery/Cardio Vascular and thoracic Surgery
--   Reproductive Medicine and Surgery -> DM - M. Ch- Reproductive Medicine and Surgery
--   Paediatric Nephrology             -> DM - Paediatrics Nephrology
--
-- Left alone on purpose, no prefixed twin exists: Neuro Anaesthesia,
-- Paediatric Gastroenterology, Paediatric Hepatology.
--
-- Data only, no schema change; safe to run twice (a second run finds no bare
-- names left). When a college listed both spellings it ends up with one entry,
-- in the position of the first, so list order does not change. At the time of
-- writing no college listed both, so this is a plain rename of 32 entries across 29 programs.
WITH m(degree, from_name, to_name) AS (
  VALUES
  ('DM/MCH', 'Thoracic Surgery', 'MCh - Thoracic Surgery/Cardio Thoracic Surgery/Cardio Vascular and thoracic Surgery'),
  ('DM/MCH', 'Reproductive Medicine and Surgery', 'DM - M. Ch- Reproductive Medicine and Surgery'),
  ('DM/MCH', 'Paediatric Nephrology', 'DM - Paediatrics Nephrology')
)
UPDATE "programs" AS p
SET "specializations" = d.merged
FROM (
  SELECT q.id, array_agg(q.s ORDER BY q.first_pos) AS merged
  FROM (
    SELECT t.id, t.s, min(t.ord) AS first_pos
    FROM (
      SELECT p2.id, COALESCE(m.to_name, u.s) AS s, u.ord
      FROM "programs" AS p2
      CROSS JOIN LATERAL unnest(p2."specializations") WITH ORDINALITY AS u(s, ord)
      LEFT JOIN m ON m.degree = p2."name" AND m.from_name = u.s
      WHERE p2."id" IN (
        SELECT p3."id"
        FROM "programs" AS p3
        CROSS JOIN LATERAL unnest(p3."specializations") AS x(s)
        JOIN m ON m.degree = p3."name" AND m.from_name = x.s
      )
    ) AS t
    GROUP BY t.id, t.s
  ) AS q
  GROUP BY q.id
) AS d
WHERE p."id" = d.id;
