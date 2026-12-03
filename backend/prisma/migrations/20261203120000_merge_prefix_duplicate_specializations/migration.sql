-- UNI-53: the same college specialization was stored twice in a degree's list,
-- once with its degree prefix ("DNB- Cardiology") and once without
-- ("Cardiology"), because the per-degree seed files spelled them differently.
-- Decision: keep the PREFIXED name. Every bare name below is renamed to the
-- prefixed spelling the degree already uses (the most-used one where two
-- prefixes exist, e.g. "DM - Cardiology" rather than "MCh - Cardiology").
--
-- Data only, no schema change; safe to run twice (a second run finds no bare
-- names left). Per program, a college that listed BOTH spellings ends up with
-- one entry, in the position of the first one, so list order doesn't change.
--
-- The list is spelled out, not computed, so what runs is exactly what was
-- reviewed. Only the DM/MCH and DNB degrees have this pattern.
WITH m(degree, from_name, to_name) AS (
  VALUES
  ('DM/MCH', 'Cardiac Anaesthesia', 'DM - Cardiac-Anaesthesia'),
  ('DM/MCH', 'Cardiology', 'DM - Cardiology'),
  ('DM/MCH', 'Clinical Hematology', 'DM - Clinical Hematology'),
  ('DM/MCH', 'Clinical Immunology & Rheumatology', 'DM - Clinical Immunology & Rheumatology'),
  ('DM/MCH', 'Clinical Pharmacology', 'DM - Clinical Pharmacology'),
  ('DM/MCH', 'Critical Care Medicine', 'DM - Critical Care Medicine'),
  ('DM/MCH', 'Endocrine Surgery', 'MCh - Endocrine Surgery'),
  ('DM/MCH', 'Endocrinology', 'DM - Endocrinology'),
  ('DM/MCH', 'Geriatric Mental Health', 'DM - Geriatric Mental Health'),
  ('DM/MCH', 'Gynaecological Oncology', 'MCh - Gynaecological Oncology'),
  ('DM/MCH', 'Hand Surgery', 'MCh - Hand Surgery'),
  ('DM/MCH', 'Head & Neck Surgery', 'MCh - Head & Neck Surgery'),
  ('DM/MCH', 'Hepato Pancreato Biliary Surgery', 'MCh - Hepato Pancreato Biliary Surgery'),
  ('DM/MCH', 'Hepatology', 'DM - Hepatology'),
  ('DM/MCH', 'Infectious Disease', 'DM - Infectious Disease'),
  ('DM/MCH', 'Interventional Radiology', 'DM - Interventional Radiology'),
  ('DM/MCH', 'Medical Gastroenterology', 'DM - Medical Gastroenterology'),
  ('DM/MCH', 'Medical Genetics', 'DM - Medical Genetics'),
  ('DM/MCH', 'Medical Oncology', 'DM - Medical Oncology'),
  ('DM/MCH', 'Neonatology', 'DM - Neonatology'),
  ('DM/MCH', 'Nephrology', 'DM - Nephrology'),
  ('DM/MCH', 'Neuro Surgery', 'MCh - Neuro Surgery'),
  ('DM/MCH', 'Neurology', 'DM - Neurology'),
  ('DM/MCH', 'Onco Pathology', 'DM - Onco Pathology'),
  ('DM/MCH', 'Organ Transplant Anaesthesia & Critical Care', 'DM - Organ Transplant Anaesthesia & Critical Care'),
  ('DM/MCH', 'Paediatric and Neonatal Anaesthesia', 'DM - Paediatric and Neonatal Anaesthesia'),
  ('DM/MCH', 'Paediatric Cardiology', 'DM - Paediatric Cardiology'),
  ('DM/MCH', 'Paediatric Neurology', 'DM - Paediatric Neurology'),
  ('DM/MCH', 'Paediatric Oncology', 'DM - Paediatric Oncology'),
  ('DM/MCH', 'Paediatric Orthopaedics', 'MCh - Paediatric Orthopaedics'),
  ('DM/MCH', 'Paediatric Surgery', 'MCh - Paediatric Surgery'),
  ('DM/MCH', 'Plastic Surgery', 'MCh - Plastic Surgery'),
  ('DM/MCH', 'Pulmonary Medicine', 'DM - Pulmonary Medicine'),
  ('DM/MCH', 'Rheumatology', 'DM - Rheumatology'),
  ('DM/MCH', 'Surgical Gastroenterology', 'MCh - Surgical Gastroenterology'),
  ('DM/MCH', 'Surgical Oncology', 'MCh - Surgical Oncology'),
  ('DM/MCH', 'Urology/Genito-Urinary Surgery', 'MCh - Urology/Genito-Urinary Surgery'),
  ('DM/MCH', 'Vascular Surgery', 'MCh - Vascular Surgery'),
  ('DM/MCH', 'Virology', 'DM - Virology'),
  ('DNB', 'Addiction Psychiatry', 'DNB- Addiction Psychiatry'),
  ('DNB', 'Anaesthesiology', 'DNB- Anaesthesiology'),
  ('DNB', 'Anatomy', 'DNB- Anatomy'),
  ('DNB', 'Biochemistry', 'DNB- Biochemistry'),
  ('DNB', 'Cardiac Anaesthesia', 'DNB- Cardiac Anaesthesia'),
  ('DNB', 'Cardiac Electrophysiology', 'DNB- Cardiac Electrophysiology'),
  ('DNB', 'Cardio Vascular & Thoracic Surgery', 'DNB- Cardio Vascular & Thoracic Surgery'),
  ('DNB', 'Cardiology', 'DNB- Cardiology'),
  ('DNB', 'Clinical Haematology', 'DNB- Clinical Haematology'),
  ('DNB', 'Clinical Immunology and Rheumatology', 'DNB- Clinical Immunology and Rheumatology'),
  ('DNB', 'Colorectal Surgery', 'DNB- Colorectal Surgery'),
  ('DNB', 'Critical Care Medicine', 'DNB- Critical Care Medicine'),
  ('DNB', 'Emergency Medicine', 'DNB- Emergency Medicine'),
  ('DNB', 'Endocrinology', 'DNB- Endocrinology'),
  ('DNB', 'Family Medicine', 'DNB- Family Medicine'),
  ('DNB', 'General Medicine', 'DNB- General Medicine'),
  ('DNB', 'General Surgery', 'DNB- General Surgery'),
  ('DNB', 'Gynaecological Oncology', 'DNB- Gynaecological Oncology'),
  ('DNB', 'Hand & Micro Surgery', 'DNB- Hand & Micro Surgery'),
  ('DNB', 'Head & Neck Oncology', 'DNB- Head & Neck Oncology'),
  ('DNB', 'Hospital Administration', 'DNB- Hospital Administration'),
  ('DNB', 'Interventional Cardiology', 'DNB- Interventional Cardiology'),
  ('DNB', 'Interventional Radiology', 'DNB- Interventional Radiology'),
  ('DNB', 'Maternal & Foetal Medicine', 'DNB- Maternal & Foetal Medicine'),
  ('DNB', 'Medical Gastroenterology', 'DNB- Medical Gastroenterology'),
  ('DNB', 'Medical Oncology', 'DNB- Medical Oncology'),
  ('DNB', 'Microbiology', 'DNB- Microbiology'),
  ('DNB', 'Minimal Access Surgery', 'DNB- Minimal Access Surgery'),
  ('DNB', 'Neonatology', 'DNB- Neonatology'),
  ('DNB', 'Nephrology', 'DNB- Nephrology'),
  ('DNB', 'Neuro Surgery', 'DNB- Neuro Surgery'),
  ('DNB', 'Neurology', 'DNB- Neurology'),
  ('DNB', 'Neurovascular Intervention', 'DNB- Neurovascular Intervention'),
  ('DNB', 'Nuclear Medicine', 'DNB- Nuclear Medicine'),
  ('DNB', 'Obstetrics and Gynaecology', 'DNB- Obstetrics and Gynaecology'),
  ('DNB', 'Ophthalmology', 'DNB- Ophthalmology'),
  ('DNB', 'Orthopaedics', 'DNB- Orthopaedics'),
  ('DNB', 'Otorhinolaryngology (ENT)', 'DNB- Otorhinolaryngology (ENT)'),
  ('DNB', 'Paediatric Anaesthesia', 'DNB- Paediatric Anaesthesia'),
  ('DNB', 'Paediatric Cardiology', 'DNB- Paediatric Cardiology'),
  ('DNB', 'Paediatric Critical Care', 'DNB- Paediatric Critical Care'),
  ('DNB', 'Paediatric Emergency Medicine', 'DNB- Paediatric Emergency Medicine'),
  ('DNB', 'Paediatric Endocrinology', 'DNB- Paediatric Endocrinology'),
  ('DNB', 'Paediatric Gastroenterology', 'DNB- Paediatric Gastroenterology'),
  ('DNB', 'Paediatric Hemato-Oncology', 'DNB- Paediatric Hemato-Oncology'),
  ('DNB', 'Paediatric Neurology', 'DNB- Paediatric Neurology'),
  ('DNB', 'Paediatric Surgery', 'DNB- Paediatric Surgery'),
  ('DNB', 'Paediatric Urology', 'DNB- Paediatric Urology'),
  ('DNB', 'Paediatrics', 'DNB- Paediatrics'),
  ('DNB', 'Pathology', 'DNB- Pathology'),
  ('DNB', 'Physiology', 'DNB- Physiology'),
  ('DNB', 'Plastic & Reconstructive Surgery', 'DNB- Plastic & Reconstructive Surgery'),
  ('DNB', 'Radiation Oncology', 'DNB- Radiation Oncology'),
  ('DNB', 'Radio Diagnosis', 'DNB- Radio Diagnosis'),
  ('DNB', 'Reproductive Medicine', 'DNB- Reproductive Medicine'),
  ('DNB', 'Respiratory Medicine', 'DNB- Respiratory Medicine'),
  ('DNB', 'Spine Surgery', 'DNB- Spine Surgery'),
  ('DNB', 'Surgical Gastroenterology', 'DNB- Surgical Gastroenterology'),
  ('DNB', 'Surgical Oncology', 'DNB- Surgical Oncology'),
  ('DNB', 'Thoracic Surgery', 'DNB- Thoracic Surgery'),
  ('DNB', 'Trauma & Acute Care Surgery', 'DNB- Trauma & Acute Care Surgery'),
  ('DNB', 'Urology', 'DNB- Urology'),
  ('DNB', 'Vascular Surgery', 'DNB- Vascular Surgery')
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
