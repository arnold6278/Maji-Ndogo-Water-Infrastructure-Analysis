# Part 1 — Beginning Our Data-Driven Journey

## Overview

This is the first part of the **Maji Ndogo Water Infrastructure Analysis** project. The goal of Part 1 is to get familiar with the `md_water_services` database, understand its structure, and correct critical data quality issues — specifically in the `well_pollution` table — before any meaningful analysis can begin.

---

## Database: `md_water_services`

The database contains **8 core tables**:

| Table | Description |
|---|---|
| `employee` | Survey staff, positions, locations, contact details |
| `location` | Geographic details for each survey site |
| `visits` | Individual field visit records (queue times, dates, visit counts) |
| `water_source` | Water source types and the population each source serves |
| `water_quality` | Subjective quality scores assigned by surveyors |
| `well_pollution` | Biological and chemical contamination measurements for wells |
| `global_water_access` | Country-level water access reference data |
| `data_dictionary` | Definitions for every column in the database |

---

## Objectives

1. Identify survey records where high-quality home taps (`subjective_quality_score = 10`) were visited more than once — flagging suspicious surveyor behaviour.
2. Detect wells labelled "Clean" in `well_pollution` that have biological contamination above the safety threshold (0.01 CFU/mL).
3. Correct mislabelled pollution descriptions and result values using targeted `UPDATE` statements.
4. Explore employee and location data to understand the survey workforce distribution.
5. Reference national-level data from `global_water_access` to contextualise local findings.

---

## Key Findings

- **Anomalous second visits:** A number of `tap_in_home` sources with a perfect quality score of 10 were recorded as having been visited twice. Since a perfect score needs no follow-up, these records indicate data entry errors or deliberate manipulation.
- **Mislabelled clean wells:** Several records in `well_pollution` had descriptions starting with "Clean" (e.g., `Clean Bacteria: E. Coli`, `Clean Bacteria: Giardia Lamblia`) despite biological readings above 0.01 CFU/mL. These were incorrect and needed to be corrected.
- **Contaminated wells marked as clean:** Beyond just the description column, the `results` column also contained "Clean" for biologically contaminated wells. All such records were updated to `Contaminated: Biological`.

---

## SQL Concepts Used

| Concept | Where Used |
|---|---|
| `SELECT`, `WHERE`, `JOIN` | Exploratory and filter queries |
| `LIKE` with wildcards | Detecting "clean" descriptions with biological exposure |
| `UPDATE ... SET ... WHERE` | Correcting pollution data in `well_pollution` |
| `COUNT(*)` | Counting affected rows before and after updates |
| `SET autocommit = 0` | Safe transaction control before bulk updates |
| `SET sql_safe_updates = 0` | Enabling condition-based UPDATEs |
| Scalar subquery | Finding the source with the maximum population served |
| `SUBSTRING_INDEX` | Robust last-name extraction for employee filtering |
| `SUM(pop_n)` | National population total from `global_water_access` |

---

## Queries at a Glance

| # | Description | Key Concept |
|---|---|---|
| 1 | Detect anomalous 2nd visits to perfect-score home taps | `JOIN`, `WHERE` filter |
| 2 | Preview mislabelled clean wells | `LIKE 'clean%'`, `biological > 0.01` |
| 3 | Check autocommit state | `@@autocommit` |
| 4 | Count records to be fixed | `COUNT(*)` pre-update check |
| 5 | Disable safe-update mode | `SET sql_safe_updates = 0` |
| 6 | Fix "Clean Bacteria: Giardia Lamblia" description | `UPDATE ... SET ... WHERE` |
| 7 | Fix "Clean Bacteria: E. Coli" description | `UPDATE ... SET ... WHERE` |
| 8 | Re-classify contaminated wells still labelled "Clean" | `UPDATE results` |
| 9 | Verify no contaminated wells remain labelled "Clean" | Post-update verification |
| 10 | Count residual mismatches (should be 0) | `COUNT(*)` post-update check |
| 11 | Inspect location records for "Bello Azibo" | `OR` condition search |
| 12 | List all Micro Biologist employees | `WHERE position = ...` |
| 13 | Find the water source serving the most people | Scalar subquery + `MAX()` |
| 14 | Spot-check source serving exactly 3998 people | Specific value lookup |
| 15 | Search data dictionary for population fields | `LIKE '%population%'` |
| 16 | Sum total population in global water access table | `SUM(pop_n)` |
| 17 | Look up Maji Ndogo in global water access | Single-country filter |
| 18 | Find Civil Engineers in Dahabu or on an avenue | Compound `AND`/`OR` filter |
| 19 | Find Field Surveyors by phone and name initials (v1) | Leading-space trick |
| 20 | Find Field Surveyors by phone and name initials (v2) | `SUBSTRING_INDEX` (improved) |
| 21 | Count genuinely clean wells | `LIKE 'Clean_%'` + `AND < 0.01` |
| 22 | Count pathogens and lingering label errors | `IN (...)`, `AND > 0.01` |

---

## Bug Notes

| Issue | Location | Fix Applied |
|---|---|---|
| Query 1 missing ON clause (cross join) | Section 1 | Kept with explanatory comment; correct form requires `visits` table join |
| Wells labelled "Clean" with biological > 0.01 | `well_pollution` | Fixed via `UPDATE` in Queries 6, 7, 8 |
| Descriptions prefixed with "Clean" for known pathogens | `well_pollution` | Fixed via `UPDATE` in Queries 6 and 7 |

---

## How to Run

1. Ensure MySQL is running and the `md_water_services` database is loaded.
2. Open the file `Part_1_Maji Ndogo_Integrated Project.sql` in MySQL Workbench (or any SQL client).
3. Execute the script from **top to bottom** in sequence. The `UPDATE` statements depend on the `SET` statements that precede them.
4. After running, confirm the `well_pollution` fix by checking that Query 10 returns `0`.

---

## Next Step

Proceed to [Part 2](README_Part2.md) — *Clustering Data to Unveil Maji Ndogo's Water Crisis* — where employee records are cleaned and water source usage patterns are analysed.
