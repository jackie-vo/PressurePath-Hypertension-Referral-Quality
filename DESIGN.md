# Design Document

By Jackie Vo

Video overview: <https://youtu.be/AfH7WVQlYsA>

## Scope

This database reviews nutrition referrals to support community hypertension programs. It uses synthetic participant records to organize blood pressure assessments, referrals, outreach attempts, completion information, and later assessments. The goal is make the pathway easier to review and identify gaps that may need attention.

The databases includes:

* Program sites: Basic information about each clinic or community-health program site, including county, type, and activity status
* Participants: Synthetic identifiers, program-site assignment, and limited demographic information
* Blood pressure assessments: Assessment dates, visit types, blood pressure readings, and recorded decisions about control status and nutrition referral recommendations
* Nutrition services: Catalog of service offerings, their categories, delivery methods, and availability
* Referrals: Connections between assessment and nutrition services, with dates and statuses for reviewing outreach and completion

My scope excludes clinical diagnosis, medical prescriptions, dietary intake records, and personally identifiable information. The intended population excludes pregnant and postpartum individuals. Since they are not recoded, this exclusion is a dataset-selection assumption rather than a database-enforced rule.

## Functional Requirements

The database supports the following activities:

* Creating, retrieving, and updating program sites, participants, assessments, nutrition services, and referrals while ensuring the schema constraints are met
* Recording multiple assessments for a participant and referrals to different nutrition services from the same assessment
* Finding active programs by county, participants with refferals to active services, and participants with refferals current marked as `contacted`
* Reviewing referral status and dates, identifying pathway inconsistencies, and examining later assessments in a participant's history
* Checking for referrals dated before assessment and reviewing database integrity and foreign-key relationships

The database doesn't send referrals, contact participants, book appointments, or decides whether a participant needs treatment. It records information rather than carrying them out.

## Representation

The database uses five SQLite tables with. Each is delcared `STRICT`, which rejects values that cannot be stored. This design requires SQLite 3.37.0 or newer.

`INTEGER` identifies age and whole-number blood pressure readings.
`TEXT` is used for names, categories, language, statuses, and dates. Each table has an integer primary key that identifies its record.

Dates are stored as `YYYY-MM-DD` text. Dates require a length of ten characters and a match with SQLite's normalized `date(value, '+0 days')` output. The use of `is` prevents an invalid value that produces `NULL`. Required dates cannot be `NULL`, while optional dates can be absent if referral rules allow it.

Foreign-key enforcement is enabled for the connection that executes `schema.sql` using `PRAGMA foreign_keys = ON;`. Any application or later connection that opens the database must also enable foreign-key enforcement.

### Entities

The database includes the following entities:

#### Program sites

The `program_sites` table represents a clinic or community-health program site. It contains:

* `site_id`: An `INTEGER` primary key that uniquely identifies the site
* `name`: A required `TEXT` value for site's name. A `UNIQUE` constraint prevents duplicate stored names
* `county`: A required `TEXT` value identifying the county associated with the site
* `site_type`: A required `TEXT` description of the setting, such as a clinic or community program.
* `active_status`: A required `TEXT` value limited to `active` or `inactive`. It defaults to `active` so a newly entered site is treated as active

All non-key fields are required. Activity status allows a site to remain in the database after it stops operating without deleting the participant relationships.

#### Participants

The `participants` table represents synthetic people enrolled at program sites. It contains:

* `participant_id`: An `INTEGER` primary key that identifies the participant in relationship with other tables
* `anonymous_id`: A required `INTEGER` with a `UNIQUE` constraint. It provides a separate label without storing their name
* `program_site`: A required `INTEGER` foreign key referencing program_sites.site_id. Each participant is assigned to one existing site
* `age_at_enrollment`: An optional `INTEGER` representing the age when the participant enrolled. It must be between 18 and 120, inclusive
* `preferred_language`: An optional `TEXT` value recording a language preference

Age and preferred language can be `NULL` to represent missing information. THerefore, the age constraint rejects ages recorded outside the range but doesn't verify adulthood when age is missing.

#### Blood pressure assessments

The `bp_assessments` table stores individual assessment records. It contains:

* `assessment_id`: An `INTEGER` primary key that identifies the assessment
* `participant_id`: A required `INTEGER` foreign key referencing `participants.participant_id`, connecting the assessment to one participant
* `assessment_date`: A required `TEXT` date that must pass the `YYYY-MM-DD` validation
* `visit_type`: A required `TEXT` category limited to `baseline`, `routine_followup`, or `post_referral_followup`
* `systolic_bp`: A required positive `INTEGER` for the systolic blood pressure reading, interpreted in mmHg
* `diastolic_bp`: A required positive `INTEGER` for the diastolic blood pressure reading, interpreted in mmHg
* `clinician_control_status`: A required `TEXT` value limited to `controlled`, `uncontrolled`, or `not_documented`. This stores the recorded assessment category rather than calculating one from the readings
* `recommended_nutrition_referral`: A required `TEXT` value limited to `yes`, `no`, or `pending`, recording whether a nutrition referral was recommended at that assessment

All non-key fields are required. An additional table-level check requires `systolic_bp` to be greater than `diastolic_bp`. These checks provide  numerical consistency; they do not establish a diagnosis or ensure that every accepted reading is clinically plausible.

#### Nutrition services

The `nutrition_services` table describes the available service catalog. It contains:

* `service_id`: An `INTEGER` primary key that identifies the service offering
* `service_name`: A required `TEXT` name with a `UNIQUE` constraint to prevent duplication of stored service name
* `category`: A required `TEXT` value limited to `rd_counseling`, `sodium_education`, `food_access_navigation`, or `nutrition_support`
* `delivery_mode`: A required `TEXT` value limited to `in_person`, `virtual`, or `hybrid`
* `active_status`: A required `TEXT` value limited to `active` or `inactive`, with `active` as the default

All non-key fields are required. The field distinguishes currently available services from ianctive offerings which allow their exisiting referrals to remain recorded.

#### Referrals

The `referrals` table connects an assessment to a nutrition service and records the status. It contains:

* `referral_id`: An `INTEGER` primary key identifying the referral
* `assessment_id`: A required `INTEGER` foreign key referencing `bp_assessments.assessment_id`. The participant is identified through that assessment rather than through a duplicate participant field in this table
* `service_id`: A required `INTEGER` foreign key referencing `nutrition_services.service_id`
* `referral_date`: A required `TEXT` date in `YYYY-MM-DD` form. If omitted, it defaults to `CURRENT_DATE`, which uses the current UTC date
* `first_contact_date`: A nullable `TEXT` date for the first outreach attempt. An attempt does not necessarily mean that the participant was successfully reached
* `last_contact_date`: A nullable `TEXT` date for the latest recorded outreach attempt. It is entered or updated by the user, not calculated automatically
* `completion_date`: A nullable `TEXT` date recording when the referral was completed
* `referral_status`: A required `TEXT` value limited to `open`, `contacted`, `scheduled`, `completed`, `declined`, `unable_to_reach`, or `cancelled`. It defaults to `open`

The three nullable date fields must contain valid canonical dates. They are restricted by the following rules:

* A supplied first-contact date must be on or after the referral date
* A last-contact date requires a first-contact date and cannot precede it
* A completion date requires a first-contact date and cannot precede it
* A referral has status `completed` if and only if it has a completion date Those values must remain consistent when a row is inserted or updated
* The statuses `contacted`, `scheduled`, `completed`, `declined`, and `unable_to_reach` require a first-contact date. An `open` or `cancelled` referral can exist before any outreach attempt is recorded

These rules permit same-day events. They do not require a last-contact date for every contacted referral or require it to be on or before completion.

A combined `UNIQUE (assessment_id, service_id)` constraint prevents a second referral for the same assessment and service. Neither field is individually unique, so one assessment can generate referrals to different services, and one service can receive referrals from many assessments.

### Relationships

The entity relationship diagram describes the relationships among the entities in the database.

![DESIGN.md](diagram.png)
As detailed by the diagram:

* Program sites enroll participants. A site can have zero or many participants. Each participant belongs to exactly one site. A site can exist before any participants are enrolled
* Participants have blood pressure assessments. A participant can have zero or many assessments. Each assessment belongs to exactly one participant. This allows a participant to be entered before their first assessment and to have repeated assessments over time
* Assessments generate referrals. An assessment can have zero or many referrals. Each referral originates from one assessment. An assessment may have no referral or may lead to referrals for several different services
* Nutrition services receive referrals. A service can have zero or many referrals. Each referral identifies exactly one service. A service can be added to the catalog before receiving any referrals

Together, these relationships allow assessments and nutrition services to have a many-to-many relationship through referrals, with at most one referral for each assessment/service pair. Participants are connected to services through their assessments and referrals

## Optimizations

Views provide reusable ways to read related records. They simplify query writing rather than a separate copy of the results.

`participants_active_rd` returns an anonymous participant that identifys referrals to `rd_counseling` services that are currently `active`, when the referral status is `open`, `contacted`, or `scheduled`.

`participant_details` combined participant identifiers, the site name, assessment information, service details, and referral dates and status. The `LEFT JOIN` structure preserves participants without assessments and assessments without refferals. It doesn't exlude inactive services and includes `service_active_status` so availability can be reviewed.

Indexes support the search and reporting patterns.
* `participant_site_age_index`, on `participants(program_site, age_at_enrollment)`, can help retrieve participants at a specific program site and narrow by age
* `assessment_participant_date_index`, on `bp_assessments(participant_id, assessment_date)`, supports assessment lookups for a participant and date-based searches
* `referral_status_date_index`, on `referrals(referral_status, referral_date)`, supports status searches, including the current `contacted` query

Column order matters in these combined indexes so that each is arranged around its leading site, participant, or status. An index doesn't guarantee that every search will run faster.

## Limitations

Some date errors are detected rather than prevented. The design contains no triggers so it does not automatically reject a referral dated before its referenced assessment or an assessment-date edit that creates the same inconsistency. The query in `queries.sql` identify these reocrds for review. A SQLite `CHECK` cannot contain a subquery to inspect the other table.

`PRAGMA integrity_check` and `PRAGMA foreign_key_check` provide separate constraint checks. The first does not check foreign-key violations, and neither substitutes for the project-specific chronology query.

Follow-up assessments are not linked to earlier referrals. The `post_referral_followup` visit type records the kind of assessment, but no field identifies which previous referral it follows. Later readings can be reviewed for a participant, but the schema does not specify which earlier referral a follow-up assessment belongs to. In `participant_details`, the referral on an assessment's row originates from that assessment; it is not automatically the referral being followed up.

Recommendation and activity fields do not block referrals. A referral can be recorded when `recommended_nutrition_referral` is `no` or `pending`, or when the service is inactive. These fields support review but are not eligibility gates. Likewise, the database stores control-status labels without verifying that they agree with the blood pressure readings.
