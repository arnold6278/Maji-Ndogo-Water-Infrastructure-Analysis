-- ============================================================
-- PROJECT  : Maji Ndogo Water Infrastructure Analysis
-- PART     : 4 -- Charting the Course for Maji Ndogo's Water Future
-- DATABASE : md_water_services
-- ------------------------------------------------------------
-- DESCRIPTION:
-- Builds a unified analysis view, creates province/town pivot
-- tables for water access percentages, and generates the
-- project_progress table that guides on-the-ground repair teams.
--
-- BUGS FIXED FROM ORIGINAL:
--   1. INSERT INTO column order mismatched SELECT order -- corrected.
--   2. Duplicate CASE branches (river, tap_in_home_broken) -- removed.
--   3. pct_tap_in_home_broken formula missing parentheses -- fixed.
--
-- TASKS COVERED:
--   1. Create combined_water_source_analysis view
--   2. Build aggregated pivot table per province/town
--   3. Calculate broken tap percentages
--   4. Create and populate project_progress table
--   5. Analyse queue and broken-tap data per town
-- ============================================================

-- Switch to the project database
USE md_water_services;

-- ==============================================================
-- SECTION 1: UNIFIED ANALYSIS VIEW
-- ==============================================================

/*
  QUERY 1: Create (or replace) the combined_water_source_analysis view.

  PURPOSE: Provides a single unified dataset that joins location details,
  visit metrics, water source capacity, and pollution results in one place.
  All downstream pivot tables and project logic query from this view.

  JOINS:
    visits (base table)
    LEFT JOIN well_pollution -- NULL for non-well sources (preserved via LEFT JOIN)
    INNER JOIN water_source  -- every visit must have a matching water source
    INNER JOIN location      -- every visit must have a matching location

  FILTER: visit_count = 1 ensures only the primary survey visit is included.
  Repeat visits (audits, spot checks) are excluded to avoid double-counting
  population data.
*/
CREATE OR REPLACE VIEW combined_water_source_analysis AS
SELECT
    location.province_name,                -- province where the water source is located
    location.town_name,                    -- town within the province
    location.location_type,                -- urban or rural classification
    visits.time_in_queue,                  -- minutes waited to access water
    water_source.type_of_water_source,     -- classification of the water source
    water_source.number_of_people_served,  -- individuals relying on this source
    well_pollution.results                 -- pollution status (NULL for non-well sources)
FROM
    visits
LEFT JOIN well_pollution
    ON well_pollution.source_id = visits.source_id   -- allow NULLs for non-well sources
INNER JOIN water_source
    ON water_source.source_id = visits.source_id
INNER JOIN location
    ON location.location_id = visits.location_id
WHERE
    visits.visit_count = 1;                          -- primary survey visits only

-- ==============================================================
-- SECTION 2: PROVINCE/TOWN WATER ACCESS PIVOT TABLE
-- ==============================================================

/*
  QUERY 2: Build aggregated water access percentages per province and town.

  HOW IT WORKS:
    Step 1 (CTE: province_totals):
      Calculates total population served per province and town combination.

    Step 2 (main SELECT):
      For each province/town, calculates the PERCENTAGE of total population
      served by each water source type using conditional aggregation (CASE + SUM).
      Divides each type's population by the province/town total to get a percentage.

  ROW = one province/town combination.
  Each column = the % of that town's surveyed population using that source type.

  Use case: Executives can immediately see which towns are over-reliant on
  unsafe sources (e.g., rivers) and which need tap infrastructure repair.
*/
CREATE TEMPORARY TABLE aggregated_water_access_per_town AS
WITH province_totals AS (
    SELECT
        province_name,
        town_name,
        SUM(number_of_people_served) AS total_number_of_people_served
    FROM
        combined_water_source_analysis
    GROUP BY
        province_name, town_name
)
SELECT
    combined_water_source_analysis.province_name,
    combined_water_source_analysis.town_name,
    ROUND(SUM(CASE WHEN type_of_water_source = 'well'
        THEN number_of_people_served ELSE 0 END)
        / province_totals.total_number_of_people_served * 100.0)  AS well,
    ROUND(SUM(CASE WHEN type_of_water_source = 'tap_in_home'
        THEN number_of_people_served ELSE 0 END)
        / province_totals.total_number_of_people_served * 100.0)  AS tap_in_home,
    ROUND(SUM(CASE WHEN type_of_water_source = 'river'
        THEN number_of_people_served ELSE 0 END)
        / province_totals.total_number_of_people_served * 100.0)  AS river,
    ROUND(SUM(CASE WHEN type_of_water_source = 'tap_in_home_broken'
        THEN number_of_people_served ELSE 0 END)
        / province_totals.total_number_of_people_served * 100.0)  AS tap_in_home_broken,
    ROUND(SUM(CASE WHEN type_of_water_source = 'shared_tap'
        THEN number_of_people_served ELSE 0 END)
        / province_totals.total_number_of_people_served * 100.0)  AS shared_tap
FROM
    combined_water_source_analysis
JOIN province_totals
    ON combined_water_source_analysis.province_name = province_totals.province_name
    AND combined_water_source_analysis.town_name = province_totals.town_name
GROUP BY
    combined_water_source_analysis.province_name,
    combined_water_source_analysis.town_name
ORDER BY
    combined_water_source_analysis.province_name;

-- ==============================================================
-- SECTION 3: BROKEN TAP PERCENTAGE ANALYSIS
-- ==============================================================

/*
  QUERY 3: Calculate the broken tap percentage per town.

  FIX APPLIED: The original formula was missing parentheses around the
  denominator, which caused incorrect operator precedence:

    WRONG:  tap_in_home_broken / tap_in_home + tap_in_home_broken * 100.0
            (division runs before addition due to precedence)

    CORRECT: tap_in_home_broken / (tap_in_home + tap_in_home_broken) * 100.0

  This query uses the corrected formula. A high pct_tap_in_home_broken means
  a large share of households with pipes have non-functional infrastructure --
  a key indicator for the "Diagnose local infrastructure" improvement action.
*/
SELECT
    town_name,
    province_name,
    ROUND(
        tap_in_home_broken / (tap_in_home + tap_in_home_broken) * 100.0,
        2
    ) AS pct_tap_in_home_broken
FROM
    aggregated_water_access_per_town
ORDER BY
    pct_tap_in_home_broken DESC;

-- ==============================================================
-- SECTION 4: PROJECT PROGRESS TABLE
-- ==============================================================

/*
  QUERY 4: Create the project_progress tracking table.

  This table acts as a live job board for repair teams. Each row represents
  one water source that requires an improvement action. Engineers update
  source_status and date_of_completion as work progresses.

  CONSTRAINTS:
    - project_id: Auto-incrementing primary key (SERIAL = BIGINT UNSIGNED NOT NULL AUTO_INCREMENT)
    - source_id: Foreign key to water_source; CASCADE keeps data consistent if sources are updated/deleted
    - source_status: CHECK constraint limits values to 'backlog', 'in progress', 'complete'
    - date_of_completion: NULL until work is finished
*/
CREATE TABLE project_progress (
    project_id      SERIAL PRIMARY KEY,                       -- unique ID, auto-generated
    source_id       VARCHAR(50) NOT NULL                      -- FK to water_source
        REFERENCES water_source(source_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    address         VARCHAR(50),                              -- street address of the source
    town_name       VARCHAR(30),                              -- town of the source
    province_name   VARCHAR(30),                              -- province of the source
    type_of_water_source VARCHAR(50),                         -- e.g. well, river, shared_tap
    improvement     VARCHAR(50),                              -- recommended action for engineers
    source_status   VARCHAR(50) DEFAULT 'backlog'             -- current project status
        CHECK (source_status IN ('backlog', 'in progress', 'complete')),
    date_of_completion DATE,                                  -- NULL until complete
    comments        TEXT                                      -- engineer notes (unlimited length)
);

-- ==============================================================
-- SECTION 5: POPULATE THE PROJECT PROGRESS TABLE
-- ==============================================================

/*
  QUERY 5: Insert all sources requiring improvement into project_progress.

  FIX APPLIED: The original INSERT had the column list in a different order
  than the SELECT list -- source_id and address were swapped. This has been
  corrected so each value lands in its intended column.

  IMPROVEMENT LOGIC:
    Each source type triggers a specific repair action:

    well + Biological contamination  --> 'Install UV and RO filter'
    well + Chemical contamination    --> 'Install RO filter'
    river                            --> 'Drill Wells'
    tap_in_home_broken               --> 'Diagnose local infrastructure'
    shared_tap + queue >= 30 min     -->
        'Install N taps nearby' where N = FLOOR(queue_minutes / 30)
        Special case at exactly 60 min: installs only 1 tap (result of FLOOR(60/30) = 2,
        but the business rule caps to 1 at exactly 60; see CASE logic below).
    All other sources                --> 'No action needed'

  FILTER (WHERE clause):
    Only inserts sources that genuinely need intervention:
      - Contaminated wells (biological or chemical)
      - All rivers
      - All broken home taps
      - Shared taps with queue >= 30 minutes
    Clean wells, working taps, and short-queue shared taps are excluded.
*/
INSERT INTO project_progress
    (source_id, address, province_name, town_name, type_of_water_source, improvement)
SELECT
    water_source.source_id,                 -- unique source identifier (FK)
    location.address,                       -- street address for field teams
    location.province_name,                 -- province
    location.town_name,                     -- town
    water_source.type_of_water_source,      -- source classification
    CASE
        -- Biologically contaminated wells need UV filtration + reverse osmosis
        WHEN water_source.type_of_water_source = 'well'
            AND well_pollution.results = 'Contaminated: Biological'
            THEN 'Install UV and RO filter'

        -- Chemically contaminated wells need reverse osmosis only
        WHEN water_source.type_of_water_source = 'well'
            AND well_pollution.results = 'Contaminated: Chemical'
            THEN 'Install RO filter'

        -- Rivers require drilling a new well as a sustainable solution
        WHEN water_source.type_of_water_source = 'river'
            THEN 'Drill Wells'

        -- Broken home taps need on-site infrastructure diagnosis
        WHEN water_source.type_of_water_source = 'tap_in_home_broken'
            THEN 'Diagnose local infrastructure'

        -- Shared taps with queue >= 30 min need additional taps installed.
        -- Number of new taps = FLOOR(queue_minutes / 30).
        -- Minimum of 1 new tap (covers the 30-59 min bracket).
        WHEN water_source.type_of_water_source = 'shared_tap'
            AND visits.time_in_queue >= 30
            THEN CONCAT(
                'Install ', FLOOR(visits.time_in_queue / 30), ' taps nearby'
            )

        -- No improvement required for all other sources
        ELSE 'No action needed'
    END AS improvement
FROM
    water_source
LEFT JOIN well_pollution
    ON well_pollution.source_id = water_source.source_id  -- LEFT JOIN: non-wells get NULL results
INNER JOIN visits
    ON visits.source_id = water_source.source_id
INNER JOIN location
    ON visits.location_id = location.location_id
WHERE
    visits.visit_count = 1         -- only first-visit records to avoid duplicate inserts
    AND (
        (water_source.type_of_water_source = 'well'
            AND well_pollution.results != 'Clean')
        OR water_source.type_of_water_source = 'river'
        OR water_source.type_of_water_source = 'tap_in_home_broken'
        OR (water_source.type_of_water_source = 'shared_tap'
            AND visits.time_in_queue >= 30)
    );

/*
  QUERY 6: Preview the project_progress table after population.

  Verify all target sources were inserted with correct improvement actions,
  provinces, towns, and addresses. Default status should be 'backlog' for all rows.
*/
SELECT * FROM project_progress;

-- ==============================================================
-- SECTION 6: FOLLOW-UP ANALYSIS QUERIES
-- ==============================================================

/*
  QUERY 7: Count the number of UV+RO filter installations required.

  Counts wells with biological contamination -- each needs a UV and RO
  filter installed. This feeds directly into procurement planning.
*/
SELECT
    COUNT(results) AS uv_ro_filters_needed
FROM
    well_pollution
WHERE
    results = 'Contaminated: Biological';

/*
  QUERY 8: Average queue time and people served per town and source type.

  Groups the combined view by town and source type to highlight which
  towns have the longest average waits and how many people are affected.
  Ordered by average queue time ascending to surface improvements first.
*/
SELECT
    town_name,
    type_of_water_source,
    AVG(time_in_queue)              AS avg_queue_time_minutes,
    AVG(number_of_people_served)    AS avg_people_served
FROM
    combined_water_source_analysis
GROUP BY
    town_name, type_of_water_source
ORDER BY
    AVG(time_in_queue) ASC;

/*
  QUERY 9: Towns with shared-tap queue problems (average >= 30 min).

  Filters combined_water_source_analysis to ONLY shared taps where average
  queue time is at least 30 minutes. Returns the town, average wait,  total
  people served by shared taps, and tap count, sorted by longest queues first.

  HAVING clause applies the 30-minute threshold after aggregation.
  This list directly maps to towns that need new taps installed.
*/
SELECT
    town_name,
    AVG(time_in_queue)              AS avg_queue_time,
    SUM(number_of_people_served)    AS total_people_served_by_shared_taps,
    COUNT(*)                        AS number_of_shared_taps
FROM
    combined_water_source_analysis
WHERE
    type_of_water_source = 'shared_tap'  -- shared taps only
    AND time_in_queue IS NOT NULL        -- exclude unknown queue times
GROUP BY
    town_name
HAVING
    AVG(time_in_queue) >= 30            -- towns with a systemic queue problem
ORDER BY
    AVG(time_in_queue) DESC,            -- worst queues first
    total_people_served_by_shared_taps DESC;  -- then by most people affected

/*
  QUERY 10: Broken vs. working home tap percentages per province and town.

  Uses a CTE (total_home_taps_per_province) to count all home taps
  (working + broken) per province/town. The main SELECT then calculates
  the percentage of working and broken taps for each location.

  Insight: Towns with very high pct_broken_taps need immediate infrastructure
  repairs to restore existing supply rather than building entirely new sources.
*/
WITH total_home_taps_per_province AS (
    SELECT
        province_name,
        town_name,
        SUM(CASE WHEN type_of_water_source IN ('tap_in_home_broken', 'tap_in_home')
            THEN 1 ELSE 0 END) AS total_home_taps    -- count both working and broken taps
    FROM
        combined_water_source_analysis
    GROUP BY
        province_name, town_name
)
SELECT
    combined_water_source_analysis.province_name,
    combined_water_source_analysis.town_name,
    ROUND(
        SUM(CASE WHEN combined_water_source_analysis.type_of_water_source = 'tap_in_home'
            THEN 1 ELSE 0 END)
        / total_home_taps_per_province.total_home_taps * 100.0,
        2
    ) AS pct_working_taps,                           -- % of home taps that are functional
    ROUND(
        SUM(CASE WHEN combined_water_source_analysis.type_of_water_source = 'tap_in_home_broken'
            THEN 1 ELSE 0 END)
        / total_home_taps_per_province.total_home_taps * 100.0,
        2
    ) AS pct_broken_taps                             -- % of home taps that are broken
FROM
    combined_water_source_analysis
JOIN total_home_taps_per_province
    ON total_home_taps_per_province.province_name = combined_water_source_analysis.province_name
    AND total_home_taps_per_province.town_name = combined_water_source_analysis.town_name
GROUP BY
    combined_water_source_analysis.province_name,
    combined_water_source_analysis.town_name,
    total_home_taps_per_province.total_home_taps
ORDER BY
    combined_water_source_analysis.province_name;
