# Part 2 — Clustering Data to Unveil Maji Ndogo's Water Crisis

## Overview

Part 2 broadens the analysis from fixing data quality issues to understanding the **full picture of Maji Ndogo's water access problem**. Employee records are standardised, location distributions are mapped, water source usage is quantified, and queue time patterns are analysed to produce actionable insights for the national water report submitted to President Naledi.

---

## Objectives

1. Standardise employee email addresses using string manipulation functions.
2. Clean phone number records by stripping leading/trailing whitespace.
3. Analyse how the survey workforce is distributed across provinces and towns.
4. Understand how many people each type of water source serves (nationally).
5. Identify the top priority individual sources for improvement efforts.
6. Measure survey duration and queue time patterns across days and hours.

---

## Key Findings

| Insight | Detail |
|---|---|
| Most locations are rural | Majority of survey records come from rural areas |
| 43% rely on shared taps | Often 2,000+ people sharing a single tap |
| 31% have home infrastructure | But ~45% of those have broken pipes |
| 18% use wells | Only ~28% of those wells are confirmed clean |
| Average queue time | Exceeds **120 minutes** nationally |
| Worst queue day | **Saturday** — highest average wait time |
| Best queue days | **Wednesday and Sunday** — shortest waits |
| Peak queue hours | Early morning and early evening |

---

## SQL Concepts Used

| Concept | Where Used |
|---|---|
| `CREATE TABLE ... AS (SELECT ...)` | Creating the employee_copy test table |
| `CONCAT`, `LOWER`, `REPLACE` | Building standardised email addresses |
| `UPDATE ... SET` | Applying email and phone changes |
| `DROP TABLE` | Removing the test copy after verification |
| `DESCRIBE` | Inspecting table schema |
| `LTRIM`, `RTRIM`, `LENGTH` | Detecting and trimming phone number whitespace |
| `GROUP BY`, `ORDER BY` | Aggregating counts per town, province, type |
| `COUNT`, `SUM`, `AVG`, `ROUND` | Statistical aggregations on visits and water sources |
| `CASE ... END` | Custom day-of-week ordering; queue status categories |
| Window functions (`DENSE_RANK`, `PARTITION BY`) | Ranking water source types and individual sources |
| Subquery (scalar) | Computing grand total for percentage calculations |
| `DAYNAME`, `HOUR`, `DATEDIFF`, `TIMEDIFF` | Date/time analysis of survey and queue data |
| Pivot table using `CASE` inside `AVG` | Queue time by hour of day × day of week |

---

## Queries at a Glance

| # | Description | Key Concept |
|---|---|---|
| 1 | Create employee_copy test table | `CREATE TABLE AS SELECT` |
| 2 | Preview new email format (dry run) | `CONCAT`, `LOWER`, `REPLACE` |
| 3 | Disable safe-update mode | `SET SQL_SAFE_UPDATES = 0` |
| 4 | Apply emails to test copy | `UPDATE employee_copy` |
| 5 | Verify email update on copy | `SELECT *` verification |
| 6 | Drop the test copy | `DROP TABLE employee_copy` |
| 7 | Apply emails to real employee table | `UPDATE employee` |
| 8 | Verify on real table | `SELECT *` verification |
| 9 | Inspect table schema | `DESCRIBE employee` |
| 10 | Check phone number lengths before trimming | `LENGTH`, `LTRIM`, `RTRIM` |
| 11 | Trim whitespace from phone numbers | `UPDATE SET LTRIM(RTRIM(...))` |
| 12 | Verify phone length is now correct | `LENGTH(phone_number)` |
| 13 | Employees per town/province | `GROUP BY province, town` |
| 14 | Visit counts per employee ID | `COUNT(visit_count)` |
| 15 | Employee details + visit counts (joined) | `JOIN employee, visits` |
| 16 | Preview full location table | `SELECT *` |
| 17 | Records per town | `COUNT GROUP BY town_name` |
| 18 | Records per province | `COUNT GROUP BY province_name` |
| 19 | Town counts within each province (window) | `COUNT() OVER (PARTITION BY ...)` |
| 20 | Town counts with ORDER BY (grouped) | `GROUP BY + ORDER BY` alternative |
| 21 | Records per location type (rural/urban) | `GROUP BY location_type` |
| 22 | Preview full water_source table | `SELECT *` |
| 23 | Data lengths in water_source columns | `LENGTH()` for each column |
| 24 | Population served + % share per source type | `SUM`, scalar subquery |
| 25 | Rank source types by total population served | `DENSE_RANK() OVER ()` |
| 26 | Top 5 individual sources per type | Subquery + `DENSE_RANK PARTITION BY` |
| 27 | Preview full visits table | `SELECT *` |
| 28 | Survey duration (first date to last date) | `DATEDIFF`, `TIMEDIFF` |
| 29 | National average queue time | `AVG(time_in_queue)` |
| 30 | Average queue time by day of week | `DAYNAME` + `CASE` ORDER |
| 31 | Daily queue breakdown (one row per day) | `DATE()`, `DAYNAME()` |
| 32 | Queue severity categories by day | `CASE` status labels |
| 33 | Visit volume and queue time by hour | `HOUR(time_of_record)` |
| 34 | Queue time pivot: hour × day of week | Conditional `AVG(CASE ...)` |
| 35 | Preview global_water_access table | `SELECT *` |
| 36 | Rank source types by average people served | `DENSE_RANK` on `AVG` |

---

## Important Notes

### Employee Email Logic
```sql
CONCAT(LOWER(REPLACE(employee_name, ' ', '.')), '@ndogowater.gov')
```
- Spaces in the name become dots: `John Doe` → `john.doe`
- Everything is lowercased
- The domain `@ndogowater.gov` is appended

### Why Test on a Copy First?
Before `UPDATE`-ing the real `employee` table, the same update was applied to `employee_copy`. This is a best practice: if the result looks wrong, the copy can simply be dropped — no rollback needed, no production data affected.

### Water Source Priority Ranking (Query 26)
The subquery uses `DENSE_RANK() OVER (PARTITION BY type_of_water_source ...)` to rank each source within its own category. This ensures, for example, the top 5 wells are compared only to other wells, not cross-contaminated with river rankings.

---

## How to Run

1. Part 1 must be completed first so that `well_pollution` data is clean.
2. Open `Part_2_Maji Ndogo_Integrated Project.sql` in your SQL client.
3. Run from **top to bottom**. The `UPDATE` statements depend on safe-update settings made earlier in the script.
4. After running, verify:
   - All employee emails follow `firstname.lastname@ndogowater.gov` format
   - All phone numbers are exactly 13 characters

---

## Next Step

Proceed to [Part 3](README_Part3.md) — *Weaving the Data Threads of Maji Ndogo's Narrative* — where an independent auditor report is used to detect data manipulation and flag potentially corrupt employees.
