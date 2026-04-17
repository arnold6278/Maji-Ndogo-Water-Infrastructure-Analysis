-- ============================================================
-- PROJECT  : Maji Ndogo Water Infrastructure Analysis
-- PART     : 2 -- Clustering Data to Unveil Maji Ndogo's Water Crisis
-- DATABASE : md_water_services
-- ------------------------------------------------------------
-- DESCRIPTION:
-- Analyses employee data integrity, location distribution,
-- water source usage and population coverage, and queue time
-- patterns. Delivers key statistics for the national water report.
--
-- TASKS COVERED:
--   1. Clean employee email addresses and phone numbers
--   2. Analyse employee and location distributions
--   3. Rank water sources by population served
--   4. Investigate survey duration and queue time trends
-- ============================================================

-- Switch to the project database
USE md_water_services;

-- ==============================================================
-- SECTION 1: EMPLOYEE EMAIL STANDARDISATION
-- ==============================================================

/*
  QUERY 1: Create a safe working copy of the employee table.

  Best practice: run and test all UPDATE operations on a copy table
  before applying changes to the live employee table. This allows
  rollback without affecting production data.
*/
CREATE TABLE
    employee_copy
AS (
    SELECT * FROM employee
);

/*
  QUERY 2: Preview the new email format before applying it.

  Format logic:
    1. Replace spaces in employee_name with dots (e.g. "John Doe" -> "john.doe")
    2. Convert the result to lowercase
    3. Append "@ndogowater.gov" as the domain

  This query is a DRY-RUN -- it only SELECTs; no data is changed here.
*/
SELECT
    CONCAT(
        LOWER(REPLACE(employee_name, ' ', '.')), '@ndogowater.gov'
    ) AS new_email
FROM
    employee_copy;

/*
  QUERY 3: Disable safe-update mode to allow UPDATE without a PK condition.
*/
SET SQL_SAFE_UPDATES = 0;

/*
  QUERY 4: Apply the new email addresses to the employee_copy table.

  Applies the same CONCAT logic from Query 2. Updating the copy first
  lets us verify the result before touching the real table.
*/
UPDATE
    employee_copy
SET
    email = CONCAT(LOWER(REPLACE(employee_name, ' ', '.')), '@ndogowater.gov');

/*
  QUERY 5: Verify the email update on the copy table looks correct.
*/
SELECT * FROM employee_copy;

/*
  QUERY 6: Drop the test copy once verification is complete.

  Removes the temporary employee_copy table to keep the schema clean.
*/
DROP TABLE employee_copy;

/*
  QUERY 7: Apply the verified email update to the real employee table.

  Only run this after confirming the copy-table results in Query 5 were correct.
*/
UPDATE
    employee
SET
    email = CONCAT(LOWER(REPLACE(employee_name, ' ', '.')), '@ndogowater.gov');

/*
  QUERY 8: Verify the email update on the real employee table.
*/
SELECT * FROM employee;

/*
  QUERY 9: Inspect the employee table schema.

  DESCRIBE shows every column's data type, nullability, and key status --
  useful for understanding what cleaning is still needed (e.g. phone_number length).
*/
DESCRIBE employee;

-- ==============================================================
-- SECTION 2: PHONE NUMBER CLEANUP
-- ==============================================================

/*
  QUERY 10: Inspect phone number lengths before trimming.

  Shows the current value, its length, the trimmed value, and trimmed length
  side by side. Identifies which records have leading/trailing whitespace
  that inflates the length beyond the expected 13 characters.
*/
SELECT
    phone_number,
    LENGTH(phone_number)              AS current_length,
    LTRIM(RTRIM(phone_number))        AS trimmed_phone_number,
    LENGTH(LTRIM(RTRIM(phone_number))) AS new_length
FROM
    employee;

/*
  QUERY 11: Strip leading and trailing whitespace from all phone numbers.

  LTRIM removes left-side spaces; RTRIM removes right-side spaces.
  Together they normalise formats such as " +26376..." or "+26376... ".
*/
UPDATE
    employee
SET
    phone_number = LTRIM(RTRIM(phone_number));

/*
  QUERY 12: Verify that all phone numbers are now the correct length.

  After trimming, every phone_number should be 13 characters in the
  Maji Ndogo format (+country code + 9-digit number).
*/
SELECT LENGTH(phone_number) FROM employee;

-- ==============================================================
-- SECTION 3: EMPLOYEE DISTRIBUTION ANALYSIS
-- ==============================================================

/*
  QUERY 13: Count employees per province and town.

  Shows how the workforce is distributed geographically. Useful for
  spotting towns with very few surveyors (potential coverage gaps).
*/
SELECT
    province_name,
    town_name,
    COUNT(town_name) AS employees_per_town
FROM
    employee
GROUP BY
    province_name, town_name;

/*
  QUERY 14: Rank employees by number of site visits (ID only).

  A quick ranking of assigned_employee_id by their total visit count.
  High visit counts may indicate overworked employees or reassignment issues.
*/
SELECT
    assigned_employee_id,
    COUNT(visit_count) AS employee_ID_visit_counts
FROM
    visits
GROUP BY
    assigned_employee_id
ORDER BY
    COUNT(visit_count) DESC;

/*
  QUERY 15: Join employee details with visit counts.

  Enriches the visit count ranking with employee name, phone, and email.
  Ordered ASC to surface employees with the fewest visits -- possible data gaps.
*/
SELECT
    employee.employee_name,
    employee.assigned_employee_id,
    employee.phone_number,
    employee.email,
    visits.assigned_employee_id       AS visits_employee_id,
    COUNT(visits.visit_count)         AS employee_visit_counts
FROM
    employee
JOIN
    visits ON employee.assigned_employee_id = visits.assigned_employee_id
GROUP BY
    employee.employee_name,
    employee.assigned_employee_id
ORDER BY
    COUNT(visits.visit_count) ASC;

-- ==============================================================
-- SECTION 4: LOCATION TABLE ANALYSIS
-- ==============================================================

/*
  QUERY 16: Preview the full location table.

  A raw inspection of all columns to understand geographic coverage
  before running aggregated location queries.
*/
SELECT * FROM location;

/*
  QUERY 17: Count survey records per town (overall).

  Identifies which towns have the most survey data points, which may
  indicate higher population density or more thorough coverage.
*/
SELECT
    town_name,
    COUNT(town_name) AS records_per_town
FROM
    location
GROUP BY
    town_name
ORDER BY
    COUNT(town_name) DESC;

/*
  QUERY 18: Count survey records per province.

  province-level breakdown of record density.
  A high count suggests either a large population or intensive surveying.
*/
SELECT
    province_name,
    COUNT(province_name) AS records_per_province
FROM
    location
GROUP BY
    province_name
ORDER BY
    COUNT(province_name) DESC;

/*
  QUERY 19: Window function -- town record counts within each province.

  Uses COUNT() OVER (PARTITION BY province_name) to show how many town
  records exist within each province, without collapsing the result to
  one row per province. Enables in-group comparisons.
*/
SELECT
    province_name,
    town_name,
    COUNT(town_name) OVER (
        PARTITION BY province_name
        ORDER BY COUNT(town_name) DESC
    ) AS records_per_town
FROM
    location
GROUP BY
    province_name, town_name
ORDER BY
    province_name;

/*
  QUERY 20: Town record counts grouped by province, ordered by frequency.

  A standard GROUP BY alternative to Query 19. Ordered to show the most
  data-rich towns first within each province -- simpler than the window function
  for straightforward reporting.
*/
SELECT
    province_name,
    town_name,
    COUNT(town_name) AS records_per_town
FROM
    location
GROUP BY
    province_name, town_name
ORDER BY
    province_name,
    COUNT(town_name) DESC;

/*
  QUERY 21: Count records by location type (rural vs. urban).

  Shows how many survey locations fall under each location type.
  A high rural count suggests most citizens lack piped/urban infrastructure.
*/
SELECT
    location_type,
    COUNT(location_type) AS records_per_location_type
FROM
    location
GROUP BY
    location_type
ORDER BY
    COUNT(location_type) DESC;

-- ==============================================================
-- SECTION 5: WATER SOURCE ANALYSIS
-- ==============================================================

/*
  QUERY 22: Preview the full water_source table.

  Raw inspection to understand the five source types (river, well,
  shared_tap, tap_in_home, tap_in_home_broken) and their key fields.
*/
SELECT * FROM water_source;

/*
  QUERY 23: Inspect data lengths in water_source columns.

  Checks the character length of key fields to detect inconsistencies,
  truncations, or unexpected value formats in source classification.
*/
SELECT
    source_id,
    LENGTH(source_id)                    AS length_source_id,
    type_of_water_source,
    LENGTH(type_of_water_source)         AS length_type,
    number_of_people_served,
    LENGTH(number_of_people_served)      AS length_people_served
FROM
    water_source;

/*
  QUERY 24: Aggregate water sources -- population served, count, and share.

  For each water source type, calculates:
    - Total population served
    - Number of distinct sources
    - Average people per source
    - Percentage of total national population served

  The subquery in the percentage calculation computes the grand total
  so each type can be expressed as a fraction of the whole.
*/
SELECT
    type_of_water_source,
    SUM(number_of_people_served)                              AS total_people_served,
    COUNT(source_id)                                          AS number_of_sources,
    ROUND(AVG(number_of_people_served), 0)                    AS avg_people_per_source,
    ROUND(
        SUM(number_of_people_served) * 100.0 / (
            SELECT SUM(number_of_people_served) FROM water_source
        ), 0
    )                                                          AS pct_of_national_population
FROM
    water_source
GROUP BY
    type_of_water_source
ORDER BY
    SUM(number_of_people_served) DESC;

/*
  QUERY 25: Rank water source types by total population served.

  DENSE_RANK ensures that if two types serve the same total population
  they receive the same rank with no gaps. Reveals which source type
  is most critical to the national water supply.
*/
SELECT
    type_of_water_source,
    SUM(number_of_people_served)        AS total_people_served,
    DENSE_RANK() OVER (
        ORDER BY SUM(number_of_people_served) DESC
    )                                   AS rank_by_population_served
FROM
    water_source
GROUP BY
    type_of_water_source;

/*
  QUERY 26: Top 5 highest-traffic individual sources per type.

  Uses a subquery with DENSE_RANK() PARTITION BY type to rank each
  source within its category. The outer query keeps only the top 5
  per type. These are the priority targets for improvement resources.

  Note: tap_in_home is excluded because it is not a shared resource
  and typically does not require external intervention.
*/
SELECT *
FROM (
    SELECT
        source_id,
        type_of_water_source,
        DENSE_RANK() OVER (
            PARTITION BY type_of_water_source
            ORDER BY number_of_people_served DESC
        ) AS priority_rank
    FROM
        water_source
    WHERE
        type_of_water_source IN ('well', 'river', 'shared_tap', 'tap_in_home_broken')
) AS ranked_sources
WHERE
    priority_rank <= 5
ORDER BY
    type_of_water_source, priority_rank;

-- ==============================================================
-- SECTION 6: VISITS TABLE AND SURVEY DURATION ANALYSIS
-- ==============================================================

/*
  QUERY 27: Preview the full visits table.

  Raw inspection of all visit records -- useful for understanding
  time_of_record, time_in_queue, visit_count, and employee assignments.
*/
SELECT * FROM visits;

/*
  QUESTION 1: How long did the national water survey take?

  QUERY 28: Find the first and last survey timestamps and compute duration.

  DATEDIFF gives total calendar days; TIMEDIFF gives exact elapsed time.
  Together they confirm the full scope of the fieldwork timeline.
*/
SELECT
    MIN(time_of_record)                                       AS first_survey_date,
    MAX(time_of_record)                                       AS last_survey_date,
    DATEDIFF(MAX(time_of_record), MIN(time_of_record))        AS days_duration,
    TIMEDIFF(MAX(time_of_record), MIN(time_of_record))        AS time_duration
FROM
    visits;

/*
  QUESTION 2: What is the average total queue time for collecting water?

  QUERY 29: Average queue time across all visits.

  High averages (>30 min) signal systemic access problems.
  Expected finding: national average exceeds 120 minutes.
*/
SELECT
    AVG(time_in_queue)              AS avg_queue_time_minutes,
    ROUND(AVG(time_in_queue), 0)    AS avg_queue_time_rounded
FROM
    visits;

/*
  QUESTION 3: How does queue time vary across days of the week?

  QUERY 30: Average queue time grouped by day, in calendar order.

  The CASE expression in ORDER BY forces chronological ordering of days
  (Monday through Sunday) rather than alphabetical ordering.
  Insight: Saturdays typically show the highest wait times.
*/
SELECT
    DAYNAME(time_of_record)             AS day_of_week,
    ROUND(AVG(time_in_queue), 1)        AS avg_queue_time,
    COUNT(*)                            AS number_of_visits,
    MIN(time_in_queue)                  AS min_wait_time,
    MAX(time_in_queue)                  AS max_wait_time
FROM
    visits
GROUP BY
    day_of_week
ORDER BY
    CASE day_of_week
        WHEN 'Monday'    THEN 1
        WHEN 'Tuesday'   THEN 2
        WHEN 'Wednesday' THEN 3
        WHEN 'Thursday'  THEN 4
        WHEN 'Friday'    THEN 5
        WHEN 'Saturday'  THEN 6
        WHEN 'Sunday'    THEN 7
    END;

/*
  QUERY 31: Daily queue time breakdown (one row per calendar date).

  More granular than Query 30 -- shows each survey day individually.
  Useful for spotting anomalies like a single very busy or very quiet day.
*/
SELECT
    DATE(time_of_record)                AS survey_date,
    DAYNAME(time_of_record)             AS day_name,
    ROUND(AVG(time_in_queue), 1)        AS avg_queue_time,
    COUNT(*)                            AS visits_that_day
FROM
    visits
GROUP BY
    DATE(time_of_record), DAYNAME(time_of_record)
ORDER BY
    survey_date;

/*
  QUESTION 4: How can we communicate queue severity effectively?

  QUERY 32: Categorise average queue time per day into status labels.

  Maps average wait times to human-readable categories:
    < 30 min    --> "Good"
    30-60 min   --> "Moderate"
    61-120 min  --> "Long"
    > 120 min   --> "Critical"

  This makes the data immediately actionable for policy communication.
*/
SELECT
    DAYNAME(time_of_record)             AS day_of_week,
    ROUND(AVG(time_in_queue), 1)        AS avg_wait_minutes,
    CASE
        WHEN AVG(time_in_queue) < 30              THEN 'Good'
        WHEN AVG(time_in_queue) BETWEEN 30 AND 60 THEN 'Moderate'
        WHEN AVG(time_in_queue) BETWEEN 61 AND 120 THEN 'Long'
        ELSE                                           'Critical'
    END                                 AS wait_status,
    COUNT(*)                            AS visits_recorded
FROM
    visits
GROUP BY
    DAYNAME(time_of_record)
ORDER BY
    avg_wait_minutes DESC;

/*
  QUESTION 5: At what time of day do people collect water?

  QUERY 33: Visit volume and queue time breakdown by hour of day.

  Groups visits by each hour (0-23) to reveal peak demand windows.
  pct_with_wait shows the proportion of visits that incurred any wait,
  helping identify hours when taps are truly overwhelmed vs. underused.
*/
SELECT
    HOUR(time_of_record)                                              AS hour_of_day,
    COUNT(*)                                                          AS visit_count,
    ROUND(AVG(time_in_queue), 1)                                      AS avg_wait_time,
    MIN(time_in_queue)                                                AS min_wait,
    MAX(time_in_queue)                                                AS max_wait,
    SUM(CASE WHEN time_in_queue > 0 THEN 1 ELSE 0 END)               AS visits_with_wait,
    ROUND(
        SUM(CASE WHEN time_in_queue > 0 THEN 1 ELSE 0 END) * 100.0
        / COUNT(*), 1
    )                                                                 AS pct_with_wait
FROM
    visits
GROUP BY
    HOUR(time_of_record)
ORDER BY
    HOUR(time_of_record);

/*
  QUESTION 6: How do queue times vary by hour AND day of week?

  QUERY 34: Pivot table -- average queue time per hour for each day.

  Each column represents a day of the week. Each row is an hour (0-23).
  Uses conditional aggregation (CASE inside AVG) to pivot the data.
  NULL cells appear for hours with no visits on that day.

  Key insight: Saturdays and Sundays during morning hours are the
  most congested time slots nationally.
*/
SELECT
    HOUR(time_of_record)                                                              AS hour_of_day,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Monday'    THEN time_in_queue END), 1) AS Monday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Tuesday'   THEN time_in_queue END), 1) AS Tuesday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Wednesday' THEN time_in_queue END), 1) AS Wednesday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Thursday'  THEN time_in_queue END), 1) AS Thursday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Friday'    THEN time_in_queue END), 1) AS Friday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Saturday'  THEN time_in_queue END), 1) AS Saturday,
    ROUND(AVG(CASE WHEN DAYNAME(time_of_record) = 'Sunday'    THEN time_in_queue END), 1) AS Sunday
FROM
    visits
GROUP BY
    HOUR(time_of_record)
ORDER BY
    HOUR(time_of_record);

-- ==============================================================
-- SECTION 7: GLOBAL WATER ACCESS REFERENCE
-- ==============================================================

/*
  QUERY 35: Preview the global_water_access reference table.

  This table contains national-level water access statistics from
  a global dataset. Used to cross-check whether Maji Ndogo's survey
  results align with or diverge from self-reported national figures.
*/
SELECT * FROM global_water_access;

/*
  QUERY 36: Rank water source types by average people served using DENSE_RANK.

  Complements Query 25 (which ranked by SUM). Ranking by AVG highlights
  which source TYPES, on a per-source basis, serve the most people --
  which may differ from which types serve the most in aggregate.
  For example, a river may serve fewer sources but each serves many people.
*/
SELECT
    type_of_water_source,
    AVG(number_of_people_served)     AS avg_people_per_source,
    DENSE_RANK() OVER (
        ORDER BY AVG(number_of_people_served) DESC
    )                                AS rank_by_avg_population_served
FROM
    water_source
GROUP BY
    type_of_water_source;
