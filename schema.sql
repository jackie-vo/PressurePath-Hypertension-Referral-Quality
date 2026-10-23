PRAGMA foreign_keys = ON;
PRAGMA foreign_keys;

-- Represent one clinic or community-health program site
CREATE TABLE "program_sites" (
    "site_id" INTEGER,
    "name" TEXT NOT NULL UNIQUE,
    "county" TEXT NOT NULL,
    "site_type" TEXT NOT NULL,
    "active_status" TEXT NOT NULL DEFAULT 'active' CHECK ("active_status" IN ('active', 'inactive')),
    PRIMARY KEY ("site_id")
) STRICT;

-- Represent one synthetic participant at a program site
CREATE TABLE "participants" (
    "participant_id" INTEGER,
    "anonymous_id" INTEGER NOT NULL UNIQUE,
    "program_site" INTEGER NOT NULL,
    "age_at_enrollment" INTEGER CHECK ("age_at_enrollment" BETWEEN 18 AND 120),
    "preferred_language" TEXT,
    PRIMARY KEY("participant_id"),
    FOREIGN KEY("program_site") REFERENCES "program_sites"("site_id")
) STRICT;

-- Represent one blood pressure assessments of one participant
CREATE TABLE "bp_assessments" (
    "assessment_id" INTEGER,
    "participant_id" INTEGER NOT NULL,
    "assessment_date" TEXT NOT NULL CHECK (
        length("assessment_date") = 10
        AND "assessment_date" IS date("assessment_date", '+0 days')
    ),
    "visit_type" TEXT NOT NULL CHECK ("visit_type" IN ('baseline', 'routine_followup', 'post_referral_followup')),
    "systolic_bp" INTEGER NOT NULL CHECK ("systolic_bp" > 0),
    "diastolic_bp" INTEGER NOT NULL CHECK ("diastolic_bp" > 0),
    "clinician_control_status" TEXT NOT NULL CHECK ("clinician_control_status" IN ('controlled', 'uncontrolled', 'not_documented')),
    "recommended_nutrition_referral" TEXT NOT NULL CHECK ("recommended_nutrition_referral" IN ('yes', 'no', 'pending')),
    PRIMARY KEY("assessment_id"),
    FOREIGN KEY("participant_id") REFERENCES "participants"("participant_id"),
    CHECK ("systolic_bp" > "diastolic_bp")
) STRICT;

-- Represent one nutrition-service offering
CREATE TABLE "nutrition_services" (
    "service_id" INTEGER,
    "service_name" TEXT NOT NULL UNIQUE,
    "category" TEXT NOT NULL CHECK ("category" IN ('rd_counseling', 'sodium_education', 'food_access_navigation', 'nutrition_support')),
    "delivery_mode" TEXT NOT NULL CHECK ("delivery_mode" IN ('in_person', 'virtual', 'hybrid')),
    "active_status" TEXT NOT NULL DEFAULT 'active' CHECK ("active_status" IN ('active', 'inactive')),
    PRIMARY KEY("service_id")
) STRICT;

-- Represent one referral from one assessment to one nutrition service
CREATE TABLE "referrals" (
    "referral_id" INTEGER,
    "assessment_id" INTEGER NOT NULL,
    "service_id" INTEGER NOT NULL,
    "referral_date" TEXT NOT NULL DEFAULT CURRENT_DATE CHECK (
        length("referral_date") = 10
        AND "referral_date" IS date("referral_date", '+0 days')
    ),
    "first_contact_date" TEXT CHECK (
        "first_contact_date" IS NULL OR (
            length("first_contact_date") = 10
            AND "first_contact_date" IS date("first_contact_date", '+0 days')
        )
    ),
    "last_contact_date" TEXT CHECK (
        "last_contact_date" IS NULL OR (
            length("last_contact_date") = 10
            AND "last_contact_date" IS date("last_contact_date", '+0 days')
        )
    ),
    "completion_date" TEXT CHECK (
        "completion_date" IS NULL OR (
            length("completion_date") = 10
            AND "completion_date" IS date("completion_date", '+0 days')
        )
    ),
    "referral_status" TEXT NOT NULL DEFAULT 'open' CHECK ("referral_status" IN ('open', 'contacted', 'scheduled', 'completed', 'declined', 'unable_to_reach', 'cancelled')),
    PRIMARY KEY("referral_id"),
    FOREIGN KEY("assessment_id") REFERENCES "bp_assessments"("assessment_id"),
    FOREIGN KEY("service_id") REFERENCES "nutrition_services"("service_id"),

    UNIQUE ("assessment_id", "service_id"),

    CHECK (
        "first_contact_date" IS NULL
        OR "first_contact_date" >= "referral_date"
    ),
    CHECK (
        "last_contact_date" IS NULL OR (
            "first_contact_date" IS NOT NULL
            AND "last_contact_date" >= "first_contact_date"
        )
    ),
    CHECK (
        "completion_date" IS NULL OR (
            "first_contact_date" IS NOT NULL
            AND "completion_date" >= "first_contact_date"
        )
    ),
    CHECK (
        ("referral_status" = 'completed')
        = ("completion_date" IS NOT NULL)
    ),
    CHECK (
        "referral_status" NOT IN (
            'contacted', 'scheduled', 'completed',
            'declined', 'unable_to_reach'
        )
        OR "first_contact_date" IS NOT NULL
    )
) STRICT;

-- Present anonymous participants with active RD counseling referrals
CREATE VIEW "participants_active_rd" AS
SELECT DISTINCT
    "participants"."anonymous_id"
FROM "participants"
JOIN "bp_assessments"
    ON "participants"."participant_id" = "bp_assessments"."participant_id"
JOIN "referrals"
    ON "bp_assessments"."assessment_id" = "referrals"."assessment_id"
JOIN "nutrition_services"
    ON "referrals"."service_id" = "nutrition_services"."service_id"
WHERE "nutrition_services"."category" = 'rd_counseling'
    AND "nutrition_services"."active_status" = 'active'
    AND "referrals"."referral_status" IN ('open', 'contacted', 'scheduled');

-- Represent participant assessment and referral pathway
CREATE VIEW "participant_details" AS
SELECT
    "participants"."participant_id",
    "participants"."anonymous_id",
    "program_sites"."name" AS "site_name",

    "bp_assessments"."assessment_id",
    "bp_assessments"."assessment_date",
    "bp_assessments"."visit_type",
    "bp_assessments"."systolic_bp",
    "bp_assessments"."diastolic_bp",
    "bp_assessments"."clinician_control_status",
    "bp_assessments"."recommended_nutrition_referral",

    "referrals"."referral_id",
    "nutrition_services"."service_id",
    "nutrition_services"."service_name",
    "nutrition_services"."category",
    "nutrition_services"."active_status" AS "service_active_status",

    "referrals"."referral_date",
    "referrals"."first_contact_date",
    "referrals"."last_contact_date",
    "referrals"."completion_date",
    "referrals"."referral_status"
FROM "participants"
LEFT JOIN "program_sites"
    ON "participants"."program_site" = "program_sites"."site_id"
LEFT JOIN "bp_assessments"
    ON "participants"."participant_id" = "bp_assessments"."participant_id"
LEFT JOIN "referrals"
    ON "bp_assessments"."assessment_id" = "referrals"."assessment_id"
LEFT JOIN "nutrition_services"
    ON "referrals"."service_id" = "nutrition_services"."service_id";

-- Index to support common participant, assessment, and referral searches
CREATE INDEX "participant_site_age_index"
ON "participants" ("program_site", "age_at_enrollment");

CREATE INDEX "assessment_participant_date_index"
ON "bp_assessments" ("participant_id", "assessment_date");

CREATE INDEX "referral_status_date_index"
ON "referrals" ("referral_status", "referral_date");
