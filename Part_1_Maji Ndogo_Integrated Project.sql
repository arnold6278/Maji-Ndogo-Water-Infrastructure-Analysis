-- ============================================================
-- PROJECT  : Maji Ndogo Water Infrastructure Analysis
-- PART     : 1 -- Beginning Our Data-Driven Journey
-- DATABASE : md_water_services
-- ------------------------------------------------------------
-- DESCRIPTION:
-- Explores the md_water_services database and corrects critical
-- data quality issues in the well_pollution table.
--
-- TASKS COVERED:
--   1. Detect anomalous second visits to high-quality home taps
--   2. Identify and fix incorrectly labelled "clean" wells
--   3. Investigate location and employee data
--   4. Understand water source population coverage
--   5. Explore global water access reference data
-- ============================================================

-- Switch to the project database
USE md_water_services;

-- ==============================================================
-- SECTION 1: DETECTING ANOMALOUS SECOND VISITS TO HOME TAPS
-- ==============================================================

/*
  QUERY 1: Find home-tap records scored 10 that were visited twice.

  If a tap_in_home source is rated 10 (perfect), revisiting it serves
  no purpose. Records where visit_count = 2 AND score = 10 AND source
  type is tap_in_home are likely surveyor errors or manipulation.

  NOTE: This query uses an implicit cross join (no ON clause).
  In production, an explicit JOIN through the visits table is preferred
  to correctly link water_quality to water_source. This form is kept
  here for educational reference only.
*/
SELECT
    water_quality.record_id,
    water_quality.subjective_quality_score,
    water_quality.visit_count,
    water_source.type_of_water_source
FROM
    water_quality
JOIN
    water_source
WHERE
    subjective_quality_score = 10   -- perfect score; no reason for a 2nd visit
    AND visit_count = 2             -- 2nd visit flags a suspicious record
    AND type_of_water_source = 'tap_in_home';

-- ==============================================================
-- SECTION 2: IDENTIFYING INCORRECTLY LABELLED CLEAN WELLS
-- ==============================================================

/*
  QUERY 2: Preview wells described as "clean" but biologically contaminated.

  Some records in well_pollution have descriptions starting with "Clean"
  yet show a biological contamination score above 0.01 CFU/mL (the safety
  threshold). These are mislabelled and must be corrected before analysis.
*/
SELECT
    *
FROM
    well_pollution
WHERE
    description LIKE 'clean%'  -- catches "Clean", "Clean Bacteria:..." etc.
    AND biological > 0.01;     -- above 0.01 CFU/mL means contaminated

/*
  QUERY 3: Disable autocommit before bulk UPDATE changes.

  Turning off autocommit allows manual transaction control. If an UPDATE
  goes wrong, we can ROLLBACK before committing.
*/
SELECT @@autocommit;  -- check current autocommit state
SET autocommit = 0;   -- disable autocommit for transaction safety

/*
  QUERY 4: Count incorrectly labelled records before fixing them.

  Always count affected rows before an UPDATE to confirm the expected
  number of changes. This count should match the rows updated in Query 6-8.
*/
SELECT
    COUNT(*)
FROM
    well_pollution
WHERE
    description LIKE 'clean%'
    AND biological > 0.01;

-- ==============================================================
-- SECTION 3: CORRECTING POLLUTION DATA IN well_pollution
-- ==============================================================

/*
  QUERY 5: Disable safe-update mode.

  MySQL safe-update mode blocks UPDATE/DELETE without a primary key
  in the WHERE clause. Disabling it allows our condition-based updates.
*/
SET sql_safe_updates = 0;

/*
  QUERY 6: Fix description -- "Clean Bacteria: Giardia Lamblia"
           rename to "Bacteria: Giardia Lamblia"

  Giardia Lamblia is a known pathogen. The "Clean" prefix is factually
  wrong and misleading. This UPDATE removes it.
*/
UPDATE
    well_pollution
SET
    description = 'Bacteria: Giardia Lamblia'
WHERE
    description = 'Clean Bacteria: Giardia Lamblia';

/*
  QUERY 7: Fix description -- "Clean Bacteria: E. Coli"
           rename to "Bacteria: E. Coli"

  E. Coli is a dangerous indicator bacterium. Same correction as Query 6.
*/
UPDATE
    well_pollution
SET
    description = 'Bacteria: E. Coli'
WHERE
    description = 'Clean Bacteria: E. Coli';

/*
  QUERY 8: Re-classify bio-contaminated wells that are still labelled "Clean".

  Any well with biological reading > 0.01 CFU/mL but still marked "Clean"
  in the results column must be updated to "Contaminated: Biological".
*/
UPDATE
    well_pollution
SET
    results = 'Contaminated: Biological'
WHERE
    biological > 0.01
    AND results = 'Clean';

/*
  QUERY 9: Verify the fix -- check no contaminated wells remain labelled "Clean".

  After the UPDATE, this should return 0 rows. Any rows returned means
  the UPDATE did not cover all affected records.
*/
SELECT
    *
FROM
    well_pollution
WHERE
    results = 'Clean'
    AND biological > 0.01;

/*
  QUERY 10: Count remaining mismatches after the fix (should be 0).
*/
SELECT
    COUNT(*)
FROM
    well_pollution
WHERE
    results = 'Clean'
    AND biological > 0.01;

-- ==============================================================
-- SECTION 4: EXPLORING THE location TABLE
-- ==============================================================

/*
  QUERY 11: Find location records linked to "Bello Azibo".

  During the corruption investigation (Part 3), we cross-reference location
  records for the province and town named "Bello Azibo" against auditor data.
*/
SELECT
    *
FROM
    location
WHERE
    province_name = 'Bello Azibo'
    OR town_name = 'Bello Azibo';

-- ==============================================================
-- SECTION 5: EXPLORING THE employee TABLE
-- ==============================================================

/*
  QUERY 12: List all Micro Biologist employees.

  Micro Biologists are responsible for well pollution sampling.
  This retrieves every employee in that role for team awareness.
*/
SELECT
    *
FROM
    employee
WHERE
    position = 'Micro Biologist';

/*
  QUERY 13: Find the water source serving the most people.

  Uses a scalar subquery to find the MAX population value, then
  retrieves the full row(s) that match -- identifies the highest-demand source.
*/
SELECT
    *
FROM
    water_source
WHERE
    number_of_people_served = (
        SELECT MAX(number_of_people_served)
        FROM water_source
    );

/*
  QUERY 14: Spot-check -- retrieve the source serving exactly 3998 people.

  Used to verify data integrity of a specific high-traffic source
  identified during analysis.
*/
SELECT
    *
FROM
    water_source
WHERE
    number_of_people_served = 3998;

-- ==============================================================
-- SECTION 6: DATA DICTIONARY AND GLOBAL REFERENCE DATA
-- ==============================================================

/*
  QUERY 15: Search data_dictionary for population-related field definitions.

  The data_dictionary documents every column in the database. This finds
  all fields whose description mentions "population" -- useful for locating
  the right columns for national-level analysis.
*/
SELECT
    *
FROM
    data_dictionary
WHERE
    description LIKE '%population%';

/*
  QUERY 16: Total population covered in global_water_access.

  Sums the pop_n column to get the total referenced population count
  across all countries in the global access table.
*/
SELECT
    SUM(pop_n)
FROM
    global_water_access;

/*
  QUERY 17: Look up Maji Ndogo in the global water access table.

  Retrieves the national-level water access statistics for Maji Ndogo
  to benchmark local survey findings against global/national data.
*/
SELECT
    *
FROM
    global_water_access
WHERE
    NAME = 'Maji Ndogo';

-- ==============================================================
-- SECTION 7: ADVANCED EMPLOYEE SEARCH QUERIES
-- ==============================================================

/*
  QUERY 18: Find Civil Engineers in Dahabu or on an avenue address.

  Used during the corruption investigation to locate specific personnel
  assigned to key infrastructure areas.
*/
SELECT
    *
FROM
    employee
WHERE
    position = 'Civil Engineer'
    AND (town_name = 'Dahabu' OR address LIKE '%avenue%');

/*
  QUERY 19: Find Field Surveyors with specific phone digits and initials.
  VERSION A -- Leading-space trick for last-name initial filtering.

  Filters surveyors whose phone numbers contain "86" or "11" AND whose
  last name starts with A or M. The leading space (" A%") is fragile;
  see Query 20 for the improved version using SUBSTRING_INDEX.
*/
SELECT
    *
FROM
    employee
WHERE
    position = 'Field Surveyor'
    AND (phone_number LIKE '%86%' OR phone_number LIKE '%11%')
    AND (employee_name LIKE ' A%' OR employee_name LIKE ' M%');

/*
  QUERY 20: Improved version of Query 19 using SUBSTRING_INDEX.
  VERSION B -- Robustly extracts the last word (surname) from employee_name
  so that initial matching works regardless of whitespace inconsistencies.
  Recommended for production use over Version A.
*/
SELECT
    *
FROM
    employee
WHERE
    position = 'Field Surveyor'
    AND (phone_number LIKE '%86%' OR phone_number LIKE '%11%')
    AND (
        SUBSTRING_INDEX(employee_name, ' ', -1) LIKE 'A%'
        OR SUBSTRING_INDEX(employee_name, ' ', -1) LIKE 'M%'
    );

-- ==============================================================
-- SECTION 8: WELL POLLUTION INTEGRITY SUMMARY COUNTS
-- ==============================================================

/*
  QUERY 21: Count wells that are genuinely clean.

  Counts wells where either:
    (a) description starts with "Clean_" (a clean label with underscore separator)
    OR
    (b) the result column is "Clean" AND biological reading is below 0.01 CFU/mL.

  Operator precedence: AND binds before OR, so (b) is evaluated as a unit.
*/
SELECT COUNT(*)
FROM   well_pollution
WHERE  description LIKE 'Clean_%'
    OR (results = 'Clean' AND biological < 0.01);

/*
  QUERY 22: Count wells with confirmed pathogens or lingering clean-label errors.

  Counts wells that are contaminated by:
    (a) specific named pathogens (Cryptosporidium or "biologically contaminated"), OR
    (b) records still marked "Clean" with biological > 0.01 (data quality check).

  This is a final QA summary count after all corrections have been applied.
*/
SELECT COUNT(*)
FROM   well_pollution
WHERE  description IN ('Parasite: Cryptosporidium', 'biologically contaminated')
    OR (results = 'Clean' AND biological > 0.01);
