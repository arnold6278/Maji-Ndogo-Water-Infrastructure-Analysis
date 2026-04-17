# Part 4 — Charting the Course for Maji Ndogo's Water Future

## Overview

Part 4 brings the entire analysis together. A unified view (`combined_water_source_analysis`) is created to consolidate all relevant data, province and town-level pivot tables reveal regional disparities, and — most importantly — the **`project_progress` table** is created and populated. This table acts as a live job board for the engineering teams who will carry out on-the-ground water infrastructure repairs across Maji Ndogo.

---

## Objectives

1. Build `combined_water_source_analysis` — a single view joining location, visit, water source, and pollution data.
2. Create a province/town pivot table showing the percentage of population relying on each water source type.
3. Calculate the proportion of broken vs. working home taps per town.
4. Design and populate the `project_progress` table with improvement actions for each problem source.
5. Run follow-up analytical queries to quantify the scale of required interventions.

---

## The `combined_water_source_analysis` View

This view is the foundation for all Part 4 queries. It eliminates the need to repeatedly write the same multi-table JOIN by providing a clean, pre-joined dataset.

```sql
CREATE OR REPLACE VIEW combined_water_source_analysis AS
SELECT
    location.province_name,
    location.town_name,
    location.location_type,
    visits.time_in_queue,
    water_source.type_of_water_source,
    water_source.number_of_people_served,
    well_pollution.results
FROM visits
LEFT JOIN well_pollution ON well_pollution.source_id = visits.source_id
INNER JOIN water_source  ON water_source.source_id  = visits.source_id
INNER JOIN location      ON location.location_id    = visits.location_id
WHERE visits.visit_count = 1;
```

**Key design decisions:**
- `LEFT JOIN well_pollution` — preserves non-well sources (which have no pollution records) as NULL rather than dropping them
- `WHERE visit_count = 1` — restricts to primary survey visits only to prevent double-counting

---

## Improvement Logic

The `project_progress` table uses this decision tree to assign the correct improvement action to each source:

| Water Source | Condition | Improvement Action |
|---|---|---|
| `well` | `results = 'Contaminated: Biological'` | Install UV and RO filter |
| `well` | `results = 'Contaminated: Chemical'` | Install RO filter |
| `river` | Any | Drill Wells |
| `tap_in_home_broken` | Any | Diagnose local infrastructure |
| `shared_tap` | `time_in_queue >= 30 min` | Install `FLOOR(queue / 30)` taps nearby |
| All others | — | No action needed |

The formula `FLOOR(time_in_queue / 30)` calculates the minimum number of additional taps needed to bring the wait time below 30 minutes. For example:
- 30–59 minutes → Install 1 tap
- 60–89 minutes → Install 2 taps
- 120+ minutes → Install 4+ taps

---

## Bugs Fixed from the Original Script

Three bugs were identified and corrected in this part:

### Bug 1 — INSERT column order mismatched the SELECT order

**Original (broken):**
```sql
INSERT INTO project_progress (source_id, address, province_name, town_name, ...)
SELECT
    location.address,        -- wrong! this goes to source_id column
    location.province_name,  -- wrong! this goes to address column
    location.town_name,
    water_source.source_id,  -- wrong! this goes to province_name column
```

**Fixed:**
```sql
INSERT INTO project_progress (source_id, address, province_name, town_name, ...)
SELECT
    water_source.source_id,  -- correctly maps to source_id
    location.address,        -- correctly maps to address
    location.province_name,  -- correctly maps to province_name
    location.town_name,      -- correctly maps to town_name
```

### Bug 2 — Duplicate CASE branches in the improvement logic

The original had `river` and `tap_in_home_broken` CASE conditions duplicated. In SQL `CASE`, only the **first matching** branch fires, so the duplicates were dead code. They were removed to keep the logic clean.

### Bug 3 — Missing parentheses in the broken-tap percentage formula

**Original (wrong operator precedence):**
```sql
ROUND(tap_in_home_broken / tap_in_home + tap_in_home_broken) * 100.0
-- Due to precedence: (tap_in_home_broken / tap_in_home) + tap_in_home_broken * 100.0
```

**Fixed (correct formula):**
```sql
ROUND(tap_in_home_broken / (tap_in_home + tap_in_home_broken) * 100.0, 2)
```

---

## SQL Concepts Used

| Concept | Where Used |
|---|---|
| `CREATE OR REPLACE VIEW` | `combined_water_source_analysis` — safely re-runnable |
| `LEFT JOIN` | Preserving non-well sources in the unified view |
| `INNER JOIN` (×2) | Linking water_source and location to visits |
| `CREATE TEMPORARY TABLE` | Province/town pivot table (session-scoped) |
| CTE (`WITH ... AS`) | `province_totals` for percentage calculations |
| Pivot table (conditional aggregation) | `SUM(CASE WHEN type = '...' THEN ... ELSE 0 END)` |
| `ROUND(..., 2)` | Percentage formatting |
| `SERIAL PRIMARY KEY` | Auto-incrementing project ID in `project_progress` |
| Foreign key (`REFERENCES`) | `source_id` FK to `water_source` |
| `ON DELETE CASCADE`, `ON UPDATE CASCADE` | Referential integrity |
| `CHECK` constraint | Limiting `source_status` to valid values |
| `DEFAULT 'backlog'` | Default status for new project records |
| `INSERT INTO ... SELECT` | Populating project_progress from live data |
| `CASE` with multiple branches | Improvement action decision tree |
| `CONCAT`, `FLOOR` | Calculating "Install N taps nearby" messages |
| `HAVING` | Post-aggregation filter for shared-tap queue problems |
| `NOT NULL` + multi-condition `WHERE` | Filtering only actionable sources for insertion |

---

## Queries at a Glance

| # | Description | Key Concept |
|---|---|---|
| 1 | Create `combined_water_source_analysis` view | `CREATE OR REPLACE VIEW` + LEFT/INNER JOINs |
| 2 | Build province/town water access pivot table | CTE + conditional `SUM(CASE ...)` |
| 3 | Calculate broken tap % per town (bug fixed) | Corrected parentheses in formula |
| 4 | Create `project_progress` table with constraints | `SERIAL`, FK, `CHECK`, `DEFAULT` |
| 5 | Populate project_progress with improvement logic | `INSERT INTO SELECT` + `CASE` tree |
| 6 | Preview the project_progress table | `SELECT *` verification |
| 7 | Count UV+RO filter installations needed | `COUNT(results)` WHERE biological |
| 8 | Avg queue time + people served per town/type | `AVG GROUP BY` from view |
| 9 | Towns with shared-tap queue problems | `HAVING AVG >= 30`, ordered by severity |
| 10 | Working vs. broken tap % per province/town | CTE + `SUM(CASE ...)` / total |

---

## Regional Highlights

| Region | Key Finding |
|---|---|
| **Sokoto** | Highest river water dependency; extreme inequality in access |
| **Amina (Amanzi)** | Over 50% of home taps are broken — critical infrastructure failure |
| **Dahabu** | Capital / politicians' city; suspiciously well-maintained infrastructure |

---

## `project_progress` Schema

| Column | Type | Constraint | Description |
|---|---|---|---|
| `project_id` | SERIAL | PRIMARY KEY | Auto-incrementing job ID |
| `source_id` | VARCHAR(50) | NOT NULL, FK → `water_source` | Source being improved |
| `address` | VARCHAR(50) | — | Street address |
| `town_name` | VARCHAR(30) | — | Town |
| `province_name` | VARCHAR(30) | — | Province |
| `type_of_water_source` | VARCHAR(50) | — | Source classification |
| `improvement` | VARCHAR(50) | — | Action for engineers |
| `source_status` | VARCHAR(50) | DEFAULT 'backlog', CHECK | 'backlog' / 'in progress' / 'complete' |
| `date_of_completion` | DATE | NULL until done | Completion date |
| `comments` | TEXT | — | Free-text engineer notes |

---

## How to Run

1. Parts 1, 2, and 3 must be completed first (especially the `well_pollution` corrections from Part 1).
2. Open `Part_4_Maji Ndogo_Integrated Project.sql` in your SQL client.
3. Run from top to bottom in sequence.
4. **Note:** The `CREATE TEMPORARY TABLE` (Query 2) only exists for the current session. If you close and reopen the connection, run Query 2 again before running Query 3.
5. After running Query 6, verify that `project_progress` contains records with `source_status = 'backlog'` for all affected sources.

---

## This is the Final Part

All four parts together form a complete end-to-end data analysis pipeline:

```
Part 1: Data quality → Fix pollution records
Part 2: Exploration  → Understand the crisis
Part 3: Integrity    → Detect corrupt employees
Part 4: Action plan  → Build the repair job board
```

Return to the [main README](README.md) for the full project summary.
