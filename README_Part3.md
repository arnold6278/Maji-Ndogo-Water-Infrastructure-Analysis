# Part 3 — Weaving the Data Threads of Maji Ndogo's Narrative

## Overview

Part 3 introduces an **independent auditor report** that was collected by an external team to verify the survey data. By comparing the auditor's true scores against the surveyors' subjective scores, this analysis identifies employees who systematically reported incorrect data — and cross-references those employees against auditor statements mentioning **cash payments**, uncovering evidence of bribery and corruption within the survey team.

---

## Objectives

1. Load the external auditor report into the `auditor_report` table.
2. Build a persistent view (`incorrect_records`) that stores all score mismatches between surveyors and the auditor.
3. Use nested CTEs to calculate per-employee error counts and compare against the group average.
4. Produce a suspect list of employees whose error rates are statistically above average.
5. Cross-reference suspects with auditor statements containing the word "cash" to identify likely bribery.

---

## Key Findings

### Corrupt Employees Identified

The following employees had **both** above-average error rates **and** auditor statements referencing cash payments:

| Employee Name |
|---|
| Zuriel Matembo |
| Malachi Mavuso |
| Bello Azibo |
| Lalitha Kaburi |

### Method
- 4 tables were joined: `auditor_report`, `visits`, `water_quality`, `employee`
- Only **first visits** (`visit_count = 1`) were used — re-visits are known to differ
- Employees with error counts **above the statistical average** were flagged
- Those flagged employees who also had **"cash" in auditor statements** were confirmed corrupt

---

## The `incorrect_records` View

The view is the centrepiece of this analysis. It captures every record where:

- The surveyor's `subjective_quality_score` ≠ the auditor's `true_water_source_score`
- Only first visits (`visit_count = 1`) are included

```sql
CREATE OR REPLACE VIEW incorrect_records AS
SELECT
    auditor_report.location_id          AS auditor_location_id,
    visits.record_id                    AS visits_record_id,
    auditor_report.true_water_source_score AS auditor_score,
    water_quality.subjective_quality_score AS surveyor_score,
    visits.visit_count,
    auditor_report.type_of_water_source AS auditor_source,
    visits.assigned_employee_id,
    employee.employee_name,
    auditor_report.statements
FROM auditor_report
INNER JOIN visits        ON auditor_report.location_id = visits.location_id
INNER JOIN water_quality ON visits.record_id = water_quality.record_id
INNER JOIN employee      ON employee.assigned_employee_id = visits.assigned_employee_id
WHERE
    water_quality.subjective_quality_score != auditor_report.true_water_source_score
    AND visits.visit_count = 1;
```

**Note:** `CREATE OR REPLACE VIEW` is used instead of just `CREATE VIEW` so the script is safely re-runnable without needing to manually drop the view first.

---

## SQL Concepts Used

| Concept | Where Used |
|---|---|
| `DROP TABLE IF EXISTS` | Safe re-runnable table creation for `auditor_report` |
| `CREATE TABLE` | Setting up the auditor report table with typed columns |
| `CREATE OR REPLACE VIEW` | Building the persistent `incorrect_records` view |
| `INNER JOIN` (×4) | Connecting auditor, visit, quality, and employee data |
| `WITH ... AS (...)` — CTEs | `incorrect_records`, `employee_error_count`, `suspect_list` |
| Nested CTEs | Building on previous CTE results within the same query |
| Scalar subquery in `WHERE` | `error_count > (SELECT AVG(...) FROM ...)` |
| `LIKE '%cash%'` | Filtering auditor statements for bribery indicators |
| `NOT IN (subquery)` | Identifying cash mentions outside the suspect list |
| `COUNT(employee_name)` | Tallying mismatches per employee |
| `AVG(error_count)` | Establishing the statistical threshold for "above average" |

---

## Queries at a Glance

| # | Description | Key Concept |
|---|---|---|
| 1 | Drop auditor_report if it exists | `DROP TABLE IF EXISTS` |
| 2 | Create auditor_report table | `CREATE TABLE` with typed columns |
| 3 | Exploratory CTE: employees above average error rate | Nested CTEs + scalar subquery |
| 4 | Create `incorrect_records` view (idempotent) | `CREATE OR REPLACE VIEW` + 4-table JOIN |
| 5 | Preview the incorrect_records view | `SELECT *` |
| 6 | Count errors per employee (full list) | CTE + `COUNT GROUP BY` |
| 7 | Build suspect list (above-average errors) | Two nested CTEs: error_count + suspect_list |
| 8 | Cross-check suspects with cash statements | `IN (suspect subquery)` + `LIKE '%cash%'` |
| 9 | Cash mentions outside the suspect list (control) | `NOT IN (suspect subquery)` + `LIKE '%cash%'` |
| 10 | Preview well_pollution table | Final verification `SELECT *` |

---

## Understanding the CTE Chain

The corruption detection logic builds in three layers:

```
Layer 1: incorrect_records view
    → All score mismatches (4-table JOIN)

Layer 2: employee_error_count CTE
    → COUNT of mismatches per employee

Layer 3: suspect_list CTE
    → Employees whose error_count > AVG(error_count)

Final filter: suspects WHERE statements LIKE '%cash%'
    → Confirmed corrupt employees
```

This approach is modular — each CTE is testable independently and can be substituted with different thresholds (e.g., 2× average instead of above-average).

---

## Bug/Improvement Notes

| Issue | Original Code | Fix Applied |
|---|---|---|
| `CREATE VIEW` would fail on re-run | `CREATE VIEW incorrect_records AS ...` | Changed to `CREATE OR REPLACE VIEW` |

---

## How to Run

1. Parts 1 and 2 must be completed first.
2. The `auditor_report` table must be populated with external data (INSERT or LOAD DATA) **after** running Query 2.
3. Open `Part_3_Maji Ndogo_Integrated Project.sql` in your SQL client.
4. Run from top to bottom.
5. After running Query 5 (`SELECT * FROM incorrect_records`), the result set should contain all score-mismatched records.

---

## Next Step

Proceed to [Part 4](README_Part4.md) — *Charting the Course for Maji Ndogo's Water Future* — where a unified analysis view is built and a `project_progress` table is created to guide on-the-ground repair teams.
