PRAGMA foreign_keys = ON;
PRAGMA foreign_keys;

-- Find the names of active program sites in Orange County
SELECT "name"
FROM "program_sites"
WHERE "county" = 'orange county' COLLATE NOCASE
    AND "active_status" = 'active'
ORDER BY "name" ASC;

-- Find participants with referrals to currently active nutrition services
SELECT DISTINCT
    "participants"."participant_id",
    "participants"."anonymous_id"
FROM "participants"
JOIN "bp_assessments"
    ON "participants"."participant_id" = "bp_assessments"."participant_id"
JOIN "referrals"
    ON "bp_assessments"."assessment_id" = "referrals"."assessment_id"
JOIN "nutrition_services"
    ON "referrals"."service_id" = "nutrition_services"."service_id"
WHERE "nutrition_services"."active_status" = 'active'
ORDER BY "participants"."participant_id" ASC;

-- Find participants whose assessments have a currently contacted referral
SELECT DISTINCT
    "participants"."participant_id",
    "participants"."anonymous_id"
FROM "participants"
JOIN "bp_assessments"
    ON "participants"."participant_id" = "bp_assessments"."participant_id"
WHERE "bp_assessments"."assessment_id" IN (
    SELECT "assessment_id"
    FROM "referrals"
    WHERE "referral_status" = 'contacted'
)
ORDER BY "participants"."participant_id" ASC;

-- Find referrals dated before referenced assessments
SELECT
    "referrals"."referral_id",
    "referrals"."assessment_id",
    "bp_assessments"."assessment_date",
    "referrals"."referral_date"
FROM "referrals"
JOIN "bp_assessments"
    ON "referrals"."assessment_id" = "bp_assessments"."assessment_id"
WHERE "referrals"."referral_date" < "bp_assessments"."assessment_date"
ORDER BY "referrals"."referral_date" ASC;

-- Add a new synthetic participant
INSERT INTO "participants" (
    "anonymous_id",
    "program_site",
    "age_at_enrollment",
    "preferred_language"
)
VALUES (
    10001,
    1,
    22,
    'english'
);

-- Add a blood pressure assessment for the participant inserted above.
INSERT INTO "bp_assessments" (
    "participant_id",
    "assessment_date",
    "visit_type",
    "systolic_bp",
    "diastolic_bp",
    "clinician_control_status",
    "recommended_nutrition_referral"
)
VALUES (
    (
        SELECT "participant_id"
        FROM "participants"
        WHERE "anonymous_id" = 10001
    ),
    '2026-09-04',
    'baseline',
    135,
    80,
    'not_documented',
    'pending'
);

PRAGMA integrity_check;
PRAGMA foreign_key_check;
