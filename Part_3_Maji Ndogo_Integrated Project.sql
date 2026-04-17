-- ============================================================
-- PROJECT  : Maji Ndogo Water Infrastructure Analysis
-- PART     : 3 -- Weaving the Data Threads of Maji Ndogo's Narrative
-- DATABASE : md_water_services
-- ------------------------------------------------------------
-- DESCRIPTION:
-- Loads an independent auditor report and cross-references it
-- against surveyor-collected data. Identifies employees with
-- above-average error rates and flags potential corruption using
-- auditor statements that mention cash payments.
--
-- TASKS COVERED:
--   1. Create the auditor_report table and load external data
--   2. Build a view of all score mismatches (incorrect_records)
--   3. Use nested CTEs to find employees with high error rates
--   4. Identify suspects linked to cash-related auditor statements
-- ============================================================

-- Switch to the project database
USE md_water_services;

-- ==============================================================
-- SECTION 1: AUDITOR REPORT TABLE SETUP
-- ==============================================================

/*
  QUERY 1: Drop the auditor_report table if it already exists.

  Using DROP TABLE IF EXISTS makes the script safely re-runnable.
  Without this, running the script a second time would error on CREATE TABLE.
*/
DROP TABLE IF EXISTS auditor_report;

/*
  QUERY 2: Create the auditor_report table.

  This table holds independently verified water source scores and
  auditor observations collected by an external team. It will be joined
  against the main survey data to detect discrepancies.

  Columns:
    location_id            -- Links to the location table (geographic reference)
    type_of_water_source   -- The source type as recorded by the auditor
    true_water_source_score-- The auditor-verified score (ground truth)
    statements             -- Free-text auditor notes (may reference cash payments)
*/
CREATE TABLE auditor_report (
    location_id            VARCHAR(32),
    type_of_water_source   VARCHAR(64),
    true_water_source_score INT DEFAULT NULL,
    statements             VARCHAR(255)
);

-- ==============================================================
-- SECTION 2: EXPLORATORY ANALYSIS -- SCORE MISMATCHES
-- ==============================================================

/*
  QUERY 3: Find employees with above-average error counts (exploratory CTE).

  This standalone query identifies employees whose subjective survey scores
  do NOT match the auditor-verified scores, then filters to those with
  more errors than the average across all employees.

  CTE 1 -- incorrect_records:
    Joins auditor_report, visits, water_quality, and employee to isolate
    first-visit records (visit_count = 1) where scores disagree.

  CTE 2 -- employee_error_count:
    Counts how many mismatches each employee has.

  Final SELECT:
    Returns employees whose error count exceeds the average error count --
    flagging those whose performance is statistically worse than peers.

  NOTE: This query is a pre-view of the logic that will be formalised
  into the CREATE VIEW below. Both produce valid results independently.
*/
WITH incorrect_records AS (
    SELECT
        auditor_report.location_id          AS auditor_location_id,
        visits.record_id                    AS visits_record_id,
        auditor_report.true_water_source_score AS auditor_score,
        water_quality.subjective_quality_score AS surveyor_score,
        visits.visit_count,
        auditor_report.type_of_water_source AS auditor_source,
        visits.assigned_employee_id,
        employee.employee_name
    FROM
        auditor_report
    INNER JOIN visits
        ON auditor_report.location_id = visits.location_id
    INNER JOIN water_quality
        ON visits.record_id = water_quality.record_id
    INNER JOIN employee
        ON employee.assigned_employee_id = visits.assigned_employee_id
    WHERE
        water_quality.subjective_quality_score != auditor_report.true_water_source_score
        AND visits.visit_count = 1   -- only first visits are relevant for accuracy checks
),
employee_error_count AS (
    SELECT
        COUNT(employee_name) AS error_count,
        employee_name
    FROM
        incorrect_records
    GROUP BY
        employee_name
    ORDER BY
        COUNT(employee_name) DESC
)
SELECT
    error_count,
    employee_name
FROM
    employee_error_count
WHERE
    error_count > (
        SELECT AVG(error_count) FROM employee_error_count
    )
ORDER BY
    error_count DESC;

-- ==============================================================
-- SECTION 3: CREATE PERSISTENT VIEW -- incorrect_records
-- ==============================================================

/*
  QUERY 4: Create (or replace) the incorrect_records view.

  This view stores the full record of score mismatches so subsequent
  queries can reference it without repeating the four-table JOIN.

  Using CREATE OR REPLACE VIEW makes the script safely re-runnable --
  the view is updated in place rather than raising a "view already exists" error.

  VIEW: incorrect_records
  PURPOSE: Find all first-visit records where the auditor score
           does not match the surveyor score.

  TABLES JOINED:
    auditor_report  -- auditor observations and true scores
    visits          -- visit details and employee assignments
    water_quality   -- surveyor subjective quality scores
    employee        -- employee names for identification

  FILTERS APPLIED:
    - subjective_quality_score != true_water_source_score (score mismatch)
    - visit_count = 1 (only first visits; repeat visits are expected to differ)

  COLUMNS:
    auditor_location_id  -- location ID from auditor_report
    visits_record_id     -- record ID from visits
    auditor_score        -- true verified score from auditor
    surveyor_score       -- subjective score from surveyor
    visit_count          -- always 1 in this view
    auditor_source       -- water source type per auditor
    assigned_employee_id -- ID of the employee who surveyed the site
    employee_name        -- full name of the employee
    statements           -- auditor free-text notes (may mention cash)
*/
CREATE OR REPLACE VIEW incorrect_records AS
SELECT
    auditor_report.location_id              AS auditor_location_id,
    visits.record_id                        AS visits_record_id,
    auditor_report.true_water_source_score  AS auditor_score,
    water_quality.subjective_quality_score  AS surveyor_score,
    visits.visit_count,
    auditor_report.type_of_water_source     AS auditor_source,
    visits.assigned_employee_id,
    employee.employee_name,
    auditor_report.statements
FROM
    auditor_report
INNER JOIN visits
    ON auditor_report.location_id = visits.location_id
INNER JOIN water_quality
    ON visits.record_id = water_quality.record_id
INNER JOIN employee
    ON employee.assigned_employee_id = visits.assigned_employee_id
WHERE
    water_quality.subjective_quality_score != auditor_report.true_water_source_score
    AND visits.visit_count = 1;

/*
  QUERY 5: Preview all rows in the incorrect_records view.

  After creating the view, verify it returns the expected mismatch records.
  Each row represents a location where an employee's score disagreed with
  the auditor's independently verified score.
*/
SELECT * FROM incorrect_records;

-- ==============================================================
-- SECTION 4: EMPLOYEE ERROR COUNT ANALYSIS
-- ==============================================================

/*
  QUERY 6: Count total mismatches per employee.

  Uses a CTE to group incorrect_records by employee_name and count how
  many score mismatches each employee has. A high count suggests either
  poor training, negligence, or deliberate score manipulation.
*/
WITH employee_error_count AS (
    SELECT
        COUNT(employee_name) AS error_count,
        employee_name
    FROM
        incorrect_records
    GROUP BY
        employee_name
    ORDER BY
        COUNT(employee_name) DESC
)
SELECT * FROM employee_error_count;

-- ==============================================================
-- SECTION 5: SUSPECT LIST (ABOVE-AVERAGE ERROR RATE)
-- ==============================================================

/*
  QUERY 7: Identify the suspect list -- employees with above-average errors.

  CTE 1 -- employee_error_count:
    Full per-employee error tally.

  CTE 2 -- suspect_list:
    Filters employees whose error count exceeds the AVERAGE error count
    across all employees. This statistical threshold separates outliers
    from normal variance.

  Final SELECT: Returns the suspect list sorted by error count descending.

  NOTE: The employees identified here are candidates for corruption
  investigation -- not confirmed culprits at this stage.
*/
WITH employee_error_count AS (
    SELECT
        COUNT(employee_name) AS error_count,
        employee_name
    FROM
        incorrect_records
    GROUP BY
        employee_name
    ORDER BY
        COUNT(employee_name) DESC
),
suspect_list AS (
    SELECT
        error_count,
        employee_name
    FROM
        employee_error_count
    WHERE
        error_count > (
            SELECT AVG(error_count) FROM employee_error_count
        )
)
SELECT * FROM suspect_list
ORDER BY error_count DESC;

-- ==============================================================
-- SECTION 6: CASH CORRELATION -- SUSPECTS
-- ==============================================================

/*
  QUERY 8: Cross-check suspects against auditor statements mentioning cash.

  Filters incorrect_records to show ONLY:
    - Employees who are on the suspect list (above-average errors) AND
    - Auditor statements containing the word "cash"

  The presence of both above-average errors AND cash-related statements
  is a strong indicator of bribery or corruption.
  These employees are named the "Corrupt Employees" in the investigation.
*/
WITH employee_error_count AS (
    SELECT
        COUNT(employee_name) AS error_count,
        employee_name
    FROM
        incorrect_records
    GROUP BY
        employee_name
    ORDER BY
        COUNT(employee_name) DESC
),
suspect_list AS (
    SELECT
        error_count,
        employee_name
    FROM
        employee_error_count
    WHERE
        error_count > (
            SELECT AVG(error_count) FROM employee_error_count
        )
)
SELECT
    auditor_location_id,
    employee_name,
    statements
FROM
    incorrect_records
WHERE
    employee_name IN (SELECT employee_name FROM suspect_list)
    AND statements LIKE '%cash%'
ORDER BY
    employee_name;

-- ==============================================================
-- SECTION 7: CASH MENTIONS OUTSIDE THE SUSPECT LIST
-- ==============================================================

/*
  QUERY 9: Find cash mentions for employees NOT on the suspect list.

  This is a control query. It checks whether employees with normal
  error rates also have auditor statements mentioning cash.

  If cash mentions are found here, it could mean:
    (a) Those employees are not yet flagged but may still be involved, OR
    (b) "cash" is mentioned in a non-suspicious context (e.g., cash prizes).

  Cross-referencing with Query 8 helps determine the significance.
*/
WITH employee_error_count AS (
    SELECT
        COUNT(employee_name) AS error_count,
        employee_name
    FROM
        incorrect_records
    GROUP BY
        employee_name
    ORDER BY
        COUNT(employee_name) DESC
),
suspect_list AS (
    SELECT
        error_count,
        employee_name
    FROM
        employee_error_count
    WHERE
        error_count > (
            SELECT AVG(error_count) FROM employee_error_count
        )
)
SELECT
    auditor_location_id,
    employee_name,
    statements
FROM
    incorrect_records
WHERE
    statements LIKE '%cash%'
    AND employee_name NOT IN (SELECT employee_name FROM suspect_list)
ORDER BY
    employee_name;

-- ==============================================================
-- SECTION 8: FINAL WELL POLLUTION CHECK
-- ==============================================================

/*
  QUERY 10: Preview the well_pollution table.

  Final inspection of well_pollution data after all updates from Part 1
  have been applied. Confirms that no contaminated wells remain
  incorrectly labelled as "Clean" before proceeding to Part 4 analysis.
*/
SELECT * FROM well_pollution;
