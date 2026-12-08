-- UNI-53: merge college specialization names that are the same course written
-- differently — capitals, "and" vs "&", or a typo — into the spelling most
-- colleges use. Data only, no schema change; safe to run twice (a second run
-- finds nothing left to rename).
--
-- Deliberately NOT here: names that differ only by a degree prefix
-- ("DNB- Cardiology" vs "Cardiology"). Which one to keep is a product decision.
--
-- Per program, each renamed value is replaced in place and a repeat of the same
-- name (a college that listed both spellings) is dropped, keeping the first
-- position so the list order doesn't change.
UPDATE "programs" AS p
SET "specializations" = d.merged
FROM (
  SELECT q.id, array_agg(q.s ORDER BY q.first_pos) AS merged
  FROM (
    SELECT t.id, t.s, min(t.ord) AS first_pos
    FROM (
      SELECT p2.id,
             CASE u.s
               WHEN 'DM - interventional radiology'    THEN 'DM - Interventional Radiology'
               WHEN 'MCh - Neurosurgery'               THEN 'MCh - Neuro Surgery'
               WHEN 'MS - Obstetrics and Gynaecology'  THEN 'MS - Obstetrics & Gynaecology'
               WHEN 'DM - Geriatic Mental Health'      THEN 'DM - Geriatric Mental Health'
               WHEN 'MD - Radio - Diagnosis'           THEN 'MD - Radiodiagnosis'
               ELSE u.s
             END AS s,
             u.ord
      FROM "programs" AS p2,
           unnest(p2."specializations") WITH ORDINALITY AS u(s, ord)
      WHERE p2."specializations" && ARRAY[
        'DM - interventional radiology',
        'MCh - Neurosurgery',
        'MS - Obstetrics and Gynaecology',
        'DM - Geriatic Mental Health',
        'MD - Radio - Diagnosis'
      ]::text[]
    ) AS t
    GROUP BY t.id, t.s
  ) AS q
  GROUP BY q.id
) AS d
WHERE p."id" = d.id;
