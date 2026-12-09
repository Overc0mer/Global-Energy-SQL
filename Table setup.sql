-- =====================================================================
-- Global Energy Consumption and Production Analysis
-- SETUP SCRIPT FOR DB BROWSER FOR SQLITE
--
-- Before running this:
--   1. File > New Database... (save it as energy.db)
--      Close the "Edit table definition" window that opens (click Cancel).
--   2. File > Import > Table from CSV file... and pick data/owid-energy-data.csv
--        Table name:                raw_import
--        Column names in first line: checked
--        Field separator: ,   Quote character: "
--      Click OK.
--
-- Then paste this whole script into the Execute SQL tab, press F5 (Execute all),
-- and press Ctrl+S (Write Changes) to save.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Step 1: typed staging table.
-- The CSV import can store numbers as text and blank cells as ''.
-- Convert blanks to NULL (missing, not zero) and text to numbers.
-- ---------------------------------------------------------------------
DROP VIEW  IF EXISTS v_country_year;
DROP TABLE IF EXISTS country_energy;
DROP TABLE IF EXISTS region_energy;
DROP TABLE IF EXISTS countries;
DROP TABLE IF EXISTS regions;
DROP TABLE IF EXISTS raw_energy;

CREATE TABLE raw_energy AS
SELECT
    TRIM(country)                              AS country,
    CAST(year AS INTEGER)                      AS year,
    NULLIF(TRIM(iso_code), '')                 AS iso_code,
    CAST(NULLIF(TRIM(population), '') AS REAL) AS population,
    CAST(NULLIF(TRIM(gdp), '') AS REAL) AS gdp,
    CAST(NULLIF(TRIM(primary_energy_consumption), '') AS REAL) AS primary_energy_consumption,
    CAST(NULLIF(TRIM(fossil_fuel_consumption), '') AS REAL) AS fossil_fuel_consumption,
    CAST(NULLIF(TRIM(low_carbon_consumption), '') AS REAL) AS low_carbon_consumption,
    CAST(NULLIF(TRIM(renewables_consumption), '') AS REAL) AS renewables_consumption,
    CAST(NULLIF(TRIM(coal_consumption), '') AS REAL) AS coal_consumption,
    CAST(NULLIF(TRIM(oil_consumption), '') AS REAL) AS oil_consumption,
    CAST(NULLIF(TRIM(gas_consumption), '') AS REAL) AS gas_consumption,
    CAST(NULLIF(TRIM(coal_production), '') AS REAL) AS coal_production,
    CAST(NULLIF(TRIM(oil_production), '') AS REAL) AS oil_production,
    CAST(NULLIF(TRIM(gas_production), '') AS REAL) AS gas_production,
    CAST(NULLIF(TRIM(energy_per_capita), '') AS REAL) AS energy_per_capita,
    CAST(NULLIF(TRIM(energy_per_gdp), '') AS REAL) AS energy_per_gdp
FROM raw_import;

-- =====================================================================
-- 01_schema.sql
-- Clean analysis tables built from the raw OWID staging table.
-- Units: energy in terawatt-hours (TWh); GDP in international-$ (2011 prices,
-- Maddison Project); population in people.
-- =====================================================================

DROP VIEW  IF EXISTS v_country_year;

-- One row per country or territory (entities with an ISO 3166 code).
CREATE TABLE countries (
    iso_code      TEXT PRIMARY KEY,
    country_name  TEXT NOT NULL UNIQUE
);

-- Aggregates used as benchmarks: World, continents, World Bank income groups.
CREATE TABLE regions (
    region_name   TEXT PRIMARY KEY,
    region_type   TEXT NOT NULL CHECK (region_type IN ('world', 'continent', 'income_group'))
);

-- Country-year fact table, 1965-2024.
CREATE TABLE country_energy (
    iso_code                    TEXT    NOT NULL REFERENCES countries (iso_code),
    year                        INTEGER NOT NULL CHECK (year BETWEEN 1965 AND 2024),
    population                  REAL CHECK (population >= 0),
    gdp                         REAL CHECK (gdp >= 0),
    primary_energy_consumption  REAL CHECK (primary_energy_consumption >= 0),
    fossil_fuel_consumption     REAL,
    low_carbon_consumption      REAL,
    renewables_consumption      REAL,
    coal_consumption            REAL,
    oil_consumption             REAL,
    gas_consumption             REAL,
    coal_production             REAL,
    oil_production              REAL,
    gas_production              REAL,
    energy_per_capita_owid      REAL,   -- kWh per person, as published by OWID (used to validate our own calculation)
    energy_per_gdp_owid         REAL,   -- kWh per international-$, as published by OWID
    PRIMARY KEY (iso_code, year)
);

-- Same measures for the benchmark aggregates.
CREATE TABLE region_energy (
    region_name                 TEXT    NOT NULL REFERENCES regions (region_name),
    year                        INTEGER NOT NULL CHECK (year BETWEEN 1965 AND 2024),
    population                  REAL,
    gdp                         REAL,
    primary_energy_consumption  REAL,
    fossil_fuel_consumption     REAL,
    low_carbon_consumption      REAL,
    renewables_consumption      REAL,
    coal_production             REAL,
    oil_production              REAL,
    gas_production              REAL,
    PRIMARY KEY (region_name, year)
);

CREATE INDEX idx_country_energy_year ON country_energy (year);

-- =====================================================================
-- 02_transform.sql
-- Staging (raw_energy) -> clean tables, plus a derived-metrics view.
-- =====================================================================

-- Countries: OWID gives ISO codes only to countries and territories;
-- aggregates (World, continents, "Europe (EI)", etc.) have no ISO code.
INSERT INTO countries (iso_code, country_name)
SELECT iso_code, MIN(country)
FROM raw_energy
WHERE iso_code IS NOT NULL
GROUP BY iso_code;

INSERT INTO regions (region_name, region_type) VALUES
    ('World',                         'world'),
    ('Africa',                        'continent'),
    ('Asia',                          'continent'),
    ('Europe',                        'continent'),
    ('North America',                 'continent'),
    ('South America',                 'continent'),
    ('Oceania',                       'continent'),
    ('High-income countries',         'income_group'),
    ('Upper-middle-income countries', 'income_group'),
    ('Lower-middle-income countries', 'income_group'),
    ('Low-income countries',          'income_group');

INSERT INTO country_energy
SELECT
    r.iso_code, r.year, r.population, r.gdp,
    r.primary_energy_consumption, r.fossil_fuel_consumption,
    r.low_carbon_consumption, r.renewables_consumption,
    r.coal_consumption, r.oil_consumption, r.gas_consumption,
    r.coal_production, r.oil_production, r.gas_production,
    r.energy_per_capita, r.energy_per_gdp
FROM raw_energy AS r
WHERE r.iso_code IS NOT NULL
  AND r.year BETWEEN 1965 AND 2024;

INSERT INTO region_energy
SELECT
    r.country, r.year, r.population, r.gdp,
    r.primary_energy_consumption, r.fossil_fuel_consumption,
    r.low_carbon_consumption, r.renewables_consumption,
    r.coal_production, r.oil_production, r.gas_production
FROM raw_energy AS r
JOIN regions AS g ON g.region_name = r.country
WHERE r.year BETWEEN 1965 AND 2024;

-- ---------------------------------------------------------------------
-- Derived metrics, calculated here rather than taken from OWID's
-- precomputed columns. 1 TWh = 1,000,000,000 kWh.
-- ---------------------------------------------------------------------
CREATE VIEW v_country_year AS
SELECT
    c.iso_code,
    c.country_name,
    e.year,
    e.population,
    e.gdp,
    e.primary_energy_consumption                               AS energy_twh,
    e.primary_energy_consumption * 1e9 / NULLIF(e.population, 0)
                                                               AS energy_per_capita_kwh,
    e.gdp / NULLIF(e.population, 0)                            AS gdp_per_capita,
    e.primary_energy_consumption * 1e9 / NULLIF(e.gdp, 0)      AS energy_per_gdp_kwh,
    e.fossil_fuel_consumption                                  AS fossil_cons_twh,
    -- Fossil production: NULL only when no fuel is reported at all.
    -- Where at least one fuel is reported, an unreported fuel counts as zero.
    CASE
        WHEN e.coal_production IS NULL
         AND e.oil_production  IS NULL
         AND e.gas_production  IS NULL THEN NULL
        ELSE COALESCE(e.coal_production, 0)
           + COALESCE(e.oil_production, 0)
           + COALESCE(e.gas_production, 0)
    END                                                        AS fossil_prod_twh,
    e.coal_production, e.oil_production, e.gas_production,
    e.renewables_consumption, e.low_carbon_consumption,
    e.energy_per_capita_owid, e.energy_per_gdp_owid
FROM country_energy AS e
JOIN countries      AS c USING (iso_code);

-- ---------------------------------------------------------------------
-- Check: should return 220 countries, 11 regions, 11,195 country-years.
-- ---------------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM countries)      AS countries,
       (SELECT COUNT(*) FROM regions)        AS regions,
       (SELECT COUNT(*) FROM country_energy) AS country_years;
-- =====================================================================
-- Global Energy Consumption and Production Analysis
-- ANALYSIS QUERIES FOR DB BROWSER FOR SQLITE
--
-- Run 01_setup.sql first. Then paste this file into the Execute SQL tab.
-- To run one query: highlight it (from WITH or SELECT down to its semicolon)
-- and press Ctrl+Enter. DB Browser shows only the last result when you run
-- everything at once, so run the queries one at a time.
-- =====================================================================


-- =====================================================================
-- 03_data_quality.sql
-- What the data covers, and where its gaps are, before any analysis.
-- =====================================================================

-- QUERY: coverage_summary
-- Headline scope of the dataset.
SELECT
    COUNT(DISTINCT CASE WHEN energy_twh IS NOT NULL THEN iso_code END)  AS countries_with_consumption,
    MIN(CASE WHEN energy_twh IS NOT NULL THEN year END)                 AS first_year,
    MAX(CASE WHEN energy_twh IS NOT NULL THEN year END)                 AS last_year,
    COUNT(DISTINCT CASE WHEN gdp IS NOT NULL THEN iso_code END)         AS countries_with_gdp,
    MAX(CASE WHEN gdp IS NOT NULL THEN year END)                        AS last_gdp_year,
    COUNT(DISTINCT CASE WHEN fossil_prod_twh IS NOT NULL THEN iso_code END) AS countries_with_fossil_production
FROM v_country_year;

-- QUERY: coverage_by_year
-- Number of countries reporting each measure, at selected years.
-- Note the break in production coverage after 2016 and the end of GDP in 2022.
SELECT
    year,
    COUNT(population)       AS population,
    COUNT(energy_twh)       AS energy_consumption,
    COUNT(gdp)              AS gdp,
    COUNT(fossil_cons_twh)  AS fossil_consumption,
    COUNT(fossil_prod_twh)  AS fossil_production
FROM v_country_year
WHERE year IN (1965, 1980, 1990, 2000, 2010, 2016, 2017, 2022, 2023, 2024)
GROUP BY year
ORDER BY year;

-- QUERY: validate_per_capita
-- Our energy-per-capita calculation (from TWh and population) should match
-- OWID's published figure. Largest percentage gaps, if any:
SELECT
    COUNT(*)                                                         AS rows_compared,
    ROUND(MAX(ABS(energy_per_capita_kwh - energy_per_capita_owid)
              / energy_per_capita_owid) * 100, 4)                    AS max_pct_difference,
    SUM(CASE WHEN ABS(energy_per_capita_kwh - energy_per_capita_owid)
                  / energy_per_capita_owid > 0.01 THEN 1 ELSE 0 END) AS rows_off_by_more_than_1pct
FROM v_country_year
WHERE energy_per_capita_kwh IS NOT NULL
  AND energy_per_capita_owid > 0;

-- QUERY: sum_of_countries_vs_world
-- Do the 218 countries add up to OWID's World total? Before 1985 the gap is
-- mostly the Soviet Union, which is reported only as a bloc (no country rows);
-- after 1990 it is international shipping/aviation fuel and statistical
-- differences.
SELECT
    w.year,
    ROUND(w.primary_energy_consumption)                        AS world_twh,
    ROUND(SUM(v.energy_twh))                                   AS sum_of_countries_twh,
    COUNT(v.energy_twh)                                        AS countries_reporting,
    ROUND(SUM(v.energy_twh) / w.primary_energy_consumption * 100, 1) AS pct_of_world
FROM region_energy AS w
JOIN v_country_year AS v ON v.year = w.year
WHERE w.region_name = 'World'
  AND w.year IN (1965, 1980, 1990, 2000, 2010, 2023)
GROUP BY w.year, w.primary_energy_consumption
ORDER BY w.year;


-- =====================================================================
-- 04_global_trends.sql
-- How world energy use has grown relative to population.
-- =====================================================================

-- QUERY: world_by_decade
-- World consumption, population and per-capita use, with growth since 1965.
WITH w AS (
    SELECT year,
           primary_energy_consumption                     AS energy_twh,
           population,
           primary_energy_consumption * 1e9 / population  AS kwh_per_person
    FROM region_energy
    WHERE region_name = 'World'
      AND (year % 10 = 5 OR year = 2024)
)
SELECT
    year,
    ROUND(energy_twh)                                                        AS energy_twh,
    ROUND(population / 1e9, 2)                                               AS population_bn,
    ROUND(kwh_per_person)                                                    AS kwh_per_person,
    ROUND(energy_twh / FIRST_VALUE(energy_twh) OVER (ORDER BY year), 2)      AS energy_x_1965,
    ROUND(population / FIRST_VALUE(population) OVER (ORDER BY year), 2)      AS population_x_1965,
    ROUND(kwh_per_person / FIRST_VALUE(kwh_per_person) OVER (ORDER BY year), 2) AS per_capita_x_1965
FROM w
ORDER BY year;

-- QUERY: income_group_gap
-- Per-capita energy use by World Bank income group, 2023
-- (latest year with consumption for every group).
WITH g AS (
    SELECT e.region_name,
           e.primary_energy_consumption               AS energy_twh,
           e.population,
           e.primary_energy_consumption * 1e9 / e.population AS kwh_per_person
    FROM region_energy e
    JOIN regions r USING (region_name)
    WHERE r.region_type = 'income_group'
      AND e.year = 2023
)
SELECT
    region_name,
    ROUND(population / 1e9, 2)                                     AS population_bn,
    ROUND(energy_twh)                                              AS energy_twh,
    ROUND(kwh_per_person)                                          AS kwh_per_person,
    ROUND(population * 100.0 / SUM(population) OVER (), 1)         AS pct_of_population,
    ROUND(energy_twh * 100.0 / SUM(energy_twh) OVER (), 1)         AS pct_of_energy,
    ROUND(kwh_per_person / MIN(kwh_per_person) OVER (), 1)         AS x_low_income
FROM g
ORDER BY kwh_per_person DESC;

-- QUERY: continent_shares
-- Where world energy demand sits: share of world consumption by continent,
-- 1965 vs 2024.
SELECT
    e.region_name,
    ROUND(SUM(CASE WHEN e.year = 1965 THEN e.primary_energy_consumption END) * 100.0
          / (SELECT primary_energy_consumption FROM region_energy
             WHERE region_name = 'World' AND year = 1965), 1)          AS pct_world_1965,
    ROUND(SUM(CASE WHEN e.year = 2024 THEN e.primary_energy_consumption END) * 100.0
          / (SELECT primary_energy_consumption FROM region_energy
             WHERE region_name = 'World' AND year = 2024), 1)          AS pct_world_2024
FROM region_energy e
JOIN regions r USING (region_name)
WHERE r.region_type = 'continent'
GROUP BY e.region_name
ORDER BY pct_world_2024 DESC;


-- =====================================================================
-- 05_country_rankings.sql
-- Largest consumers in total and per person. 2023 is the latest year with
-- consumption for all 218 countries (2024 covers 79).
-- =====================================================================

-- QUERY: top_consumers_2023
SELECT
    RANK() OVER (ORDER BY energy_twh DESC)                    AS rank,
    country_name,
    ROUND(energy_twh)                                         AS energy_twh,
    ROUND(energy_twh * 100.0 / SUM(energy_twh) OVER (), 1)    AS pct_of_country_total,
    ROUND(population * 100.0 / SUM(population) OVER (), 1)    AS pct_of_population,
    ROUND(energy_per_capita_kwh)                              AS kwh_per_person
FROM v_country_year
WHERE year = 2023 AND energy_twh IS NOT NULL
ORDER BY energy_twh DESC
LIMIT 10;

-- QUERY: concentration_1990_vs_2023
-- How concentrated is consumption? Share of the World total held by the
-- top 5 / top 10 countries. Starts in 1990: before 1991 the Soviet Union is
-- reported only as a bloc, so earlier country rankings would leave it out.
WITH ranked AS (
    SELECT v.year, v.energy_twh, w.primary_energy_consumption AS world_twh,
           ROW_NUMBER() OVER (PARTITION BY v.year ORDER BY v.energy_twh DESC) AS rn
    FROM v_country_year v
    JOIN region_energy w ON w.region_name = 'World' AND w.year = v.year
    WHERE v.year IN (1990, 2023) AND v.energy_twh IS NOT NULL
)
SELECT
    year,
    ROUND(SUM(CASE WHEN rn <= 5  THEN energy_twh END) * 100.0 / MAX(world_twh), 1) AS top5_pct_of_world,
    ROUND(SUM(CASE WHEN rn <= 10 THEN energy_twh END) * 100.0 / MAX(world_twh), 1) AS top10_pct_of_world
FROM ranked
GROUP BY year
ORDER BY year;

-- QUERY: per_capita_highest_2023
-- Highest per-person use among countries of 1 million+ people.
SELECT
    country_name,
    ROUND(energy_per_capita_kwh)     AS kwh_per_person,
    ROUND(population / 1e6, 1)       AS population_mn
FROM v_country_year
WHERE year = 2023 AND population >= 1e6 AND energy_per_capita_kwh IS NOT NULL
ORDER BY energy_per_capita_kwh DESC
LIMIT 10;

-- QUERY: per_capita_lowest_2023
SELECT
    country_name,
    ROUND(energy_per_capita_kwh)     AS kwh_per_person,
    ROUND(population / 1e6, 1)       AS population_mn
FROM v_country_year
WHERE year = 2023 AND population >= 1e6 AND energy_per_capita_kwh IS NOT NULL
ORDER BY energy_per_capita_kwh ASC
LIMIT 10;

-- QUERY: biggest_movers_1990_2023
-- Largest absolute increases in consumption since 1990.
SELECT
    a.country_name,
    ROUND(a.energy_twh)                            AS twh_1990,
    ROUND(b.energy_twh)                            AS twh_2023,
    ROUND(b.energy_twh - a.energy_twh)             AS change_twh,
    ROUND((b.energy_twh / a.energy_twh - 1) * 100) AS pct_change
FROM v_country_year a
JOIN v_country_year b ON b.iso_code = a.iso_code AND b.year = 2023
WHERE a.year = 1990 AND a.energy_twh > 0
ORDER BY change_twh DESC
LIMIT 10;


-- =====================================================================
-- 06_production_vs_consumption.sql
-- Which countries produce more fossil energy than they use, and which
-- depend on imports.
--
-- Fossil production = coal + oil + gas production (TWh).
-- Fossil consumption = primary energy from fossil fuels (TWh).
-- Both come from the Energy Institute Statistical Review for the ~79
-- countries it reports individually. The EI lists every significant producer,
-- so a covered country with no production reported is treated as producing 0.
-- Ratio > 1 = net exporter of fossil energy; < 1 = net importer.
-- =====================================================================

-- QUERY: self_sufficiency_2024
-- production_reported = 0 marks the countries whose output is too small for
-- the EI to list separately; their ratios are lower bounds.
WITH t AS (
    SELECT country_name,
           COALESCE(fossil_prod_twh, 0)   AS prod_twh,
           fossil_cons_twh                AS cons_twh,
           fossil_prod_twh IS NOT NULL    AS production_reported
    FROM v_country_year
    WHERE year = 2024 AND fossil_cons_twh > 0
)
SELECT
    country_name,
    ROUND(prod_twh)                        AS fossil_prod_twh,
    ROUND(cons_twh)                        AS fossil_cons_twh,
    ROUND(prod_twh - cons_twh)             AS net_surplus_twh,
    ROUND(prod_twh / cons_twh, 2)          AS self_sufficiency_ratio,
    CASE
        WHEN prod_twh / cons_twh >= 1.5 THEN 'Major net exporter'
        WHEN prod_twh / cons_twh >= 1.0 THEN 'Net exporter'
        WHEN prod_twh / cons_twh >= 0.5 THEN 'Partial importer'
        ELSE 'Import-dependent'
    END                                    AS position,
    production_reported
FROM t
ORDER BY net_surplus_twh DESC;

-- QUERY: self_sufficiency_categories_2024
WITH t AS (
    SELECT COALESCE(fossil_prod_twh, 0) / fossil_cons_twh AS ratio, fossil_cons_twh
    FROM v_country_year
    WHERE year = 2024 AND fossil_cons_twh > 0
)
SELECT
    CASE
        WHEN ratio >= 1.5 THEN '1 Major net exporter (>=1.5)'
        WHEN ratio >= 1.0 THEN '2 Net exporter (1.0-1.5)'
        WHEN ratio >= 0.5 THEN '3 Partial importer (0.5-1.0)'
        ELSE                   '4 Import-dependent (<0.5)'
    END                                            AS position,
    COUNT(*)                                       AS countries,
    ROUND(SUM(fossil_cons_twh) * 100.0
          / SUM(SUM(fossil_cons_twh)) OVER (), 1)  AS pct_of_fossil_consumption
FROM t
GROUP BY 1
ORDER BY 1;

-- QUERY: self_sufficiency_over_time
-- How the position of five large economies has shifted (every 10 years).
SELECT
    year,
    ROUND(MAX(CASE WHEN iso_code = 'USA' THEN fossil_prod_twh / fossil_cons_twh END), 2) AS united_states,
    ROUND(MAX(CASE WHEN iso_code = 'CHN' THEN fossil_prod_twh / fossil_cons_twh END), 2) AS china,
    ROUND(MAX(CASE WHEN iso_code = 'IND' THEN fossil_prod_twh / fossil_cons_twh END), 2) AS india,
    ROUND(MAX(CASE WHEN iso_code = 'GBR' THEN fossil_prod_twh / fossil_cons_twh END), 2) AS united_kingdom,
    ROUND(MAX(CASE WHEN iso_code = 'NOR' THEN fossil_prod_twh / fossil_cons_twh END), 2) AS norway
FROM v_country_year
WHERE year % 10 = 5 OR year = 2024
GROUP BY year
ORDER BY year;

-- QUERY: us_turnaround
-- U.S. fossil balance: the year of the largest deficit, and the first year
-- after it that production again exceeded consumption.
WITH us AS (
    SELECT year, fossil_prod_twh - fossil_cons_twh AS net_twh,
           fossil_prod_twh / fossil_cons_twh       AS ratio
    FROM v_country_year
    WHERE iso_code = 'USA'
)
SELECT 'Largest deficit' AS milestone, year, ROUND(net_twh) AS net_twh, ROUND(ratio, 2) AS ratio
FROM (SELECT * FROM us ORDER BY net_twh ASC LIMIT 1)
UNION ALL
SELECT 'Return to net exporter', year, ROUND(net_twh), ROUND(ratio, 2)
FROM (SELECT * FROM us
      WHERE net_twh > 0
        AND year > (SELECT year FROM us ORDER BY net_twh ASC LIMIT 1)
      ORDER BY year LIMIT 1)
UNION ALL
SELECT 'Latest year', year, ROUND(net_twh), ROUND(ratio, 2)
FROM (SELECT * FROM us ORDER BY year DESC LIMIT 1);

-- QUERY: top_producers_share
-- Share of world fossil production held by the five largest producers,
-- 1990 vs 2024 (1990 rather than 1965 because the USSR has no country rows).
WITH p AS (
    SELECT v.year, v.country_name, v.fossil_prod_twh,
           w.coal_production + w.oil_production + w.gas_production AS world_prod,
           ROW_NUMBER() OVER (PARTITION BY v.year ORDER BY v.fossil_prod_twh DESC) AS rn
    FROM v_country_year v
    JOIN region_energy w ON w.region_name = 'World' AND w.year = v.year
    WHERE v.year IN (1990, 2024) AND v.fossil_prod_twh IS NOT NULL
)
SELECT year, rn AS rank, country_name,
       ROUND(fossil_prod_twh)                       AS fossil_prod_twh,
       ROUND(fossil_prod_twh * 100.0 / world_prod, 1) AS pct_of_world
FROM p
WHERE rn <= 5
ORDER BY year, rn;


-- =====================================================================
-- 07_growth_population_gdp.sql
-- Has energy use grown in step with population and the economy?
-- Window: 1990-2022 (2022 is the last year of the Maddison GDP series).
-- =====================================================================

-- QUERY: growth_by_country
-- Total % change, 1990 to 2022, largest economies first.
WITH pair AS (
    SELECT a.country_name,
           a.energy_twh AS e0, b.energy_twh AS e1,
           a.population AS p0, b.population AS p1,
           a.gdp        AS g0, b.gdp        AS g1
    FROM v_country_year a
    JOIN v_country_year b ON b.iso_code = a.iso_code AND b.year = 2022
    WHERE a.year = 1990
      AND a.energy_twh > 0 AND b.energy_twh > 0
      AND a.gdp > 0 AND b.gdp > 0
      AND a.population > 0 AND b.population > 0
)
SELECT
    country_name,
    ROUND((g1 / g0 - 1) * 100) AS gdp_change_pct,
    ROUND((p1 / p0 - 1) * 100) AS population_change_pct,
    ROUND((e1 / e0 - 1) * 100) AS energy_change_pct,
    CASE
        WHEN g1 > g0 AND e1 < e0           THEN 'Absolute decoupling'
        WHEN g1 > g0 AND e1 / e0 < g1 / g0 THEN 'Relative decoupling'
        WHEN g1 > g0                       THEN 'Energy grew faster than GDP'
        ELSE 'GDP fell'
    END                        AS pattern
FROM pair
ORDER BY g1 DESC;

-- QUERY: growth_pattern_counts
WITH pair AS (
    SELECT a.energy_twh AS e0, b.energy_twh AS e1, a.gdp AS g0, b.gdp AS g1,
           b.energy_twh AS weight
    FROM v_country_year a
    JOIN v_country_year b ON b.iso_code = a.iso_code AND b.year = 2022
    WHERE a.year = 1990
      AND a.energy_twh > 0 AND b.energy_twh > 0 AND a.gdp > 0 AND b.gdp > 0
),
c AS (
    SELECT weight,
           CASE
               WHEN g1 > g0 AND e1 < e0 THEN '1 Absolute decoupling (GDP up, energy down)'
               WHEN g1 > g0 AND (e1 / e0) < (g1 / g0) THEN '2 Relative decoupling (energy grew slower than GDP)'
               WHEN g1 > g0 THEN '3 Energy grew faster than GDP'
               ELSE '4 GDP fell'
           END AS pattern
    FROM pair
)
SELECT pattern,
       COUNT(*)                                                    AS countries,
       ROUND(SUM(weight) * 100.0 / SUM(SUM(weight)) OVER (), 1)    AS pct_of_2022_energy
FROM c
GROUP BY pattern
ORDER BY pattern;

-- QUERY: world_growth_decomposition
-- Sum of the countries with complete data in both years, so the totals
-- compare like with like.
WITH pair AS (
    SELECT a.energy_twh e0, b.energy_twh e1, a.population p0, b.population p1, a.gdp g0, b.gdp g1
    FROM v_country_year a
    JOIN v_country_year b ON b.iso_code = a.iso_code AND b.year = 2022
    WHERE a.year = 1990
      AND a.energy_twh > 0 AND b.energy_twh > 0 AND a.gdp > 0 AND b.gdp > 0
)
SELECT
    COUNT(*)                                                                AS countries,
    ROUND((SUM(e1) / SUM(e0) - 1) * 100, 1)                                 AS energy_growth_pct,
    ROUND((SUM(p1) / SUM(p0) - 1) * 100, 1)                                 AS population_growth_pct,
    ROUND((SUM(g1) / SUM(g0) - 1) * 100, 1)                                 AS gdp_growth_pct,
    ROUND(((SUM(e1) / SUM(p1)) / (SUM(e0) / SUM(p0)) - 1) * 100, 1)         AS energy_per_person_growth_pct,
    ROUND(((SUM(g1) / SUM(p1)) / (SUM(g0) / SUM(p0)) - 1) * 100, 1)         AS gdp_per_person_growth_pct,
    ROUND(((SUM(e1) / SUM(g1)) / (SUM(e0) / SUM(g0)) - 1) * 100, 1)         AS energy_per_gdp_change_pct
FROM pair;

-- QUERY: income_quartiles_2022
-- Countries split into quartiles by GDP per person: energy use per person
-- rises steeply with income.
WITH q AS (
    SELECT country_name, gdp_per_capita, energy_per_capita_kwh,
           NTILE(4) OVER (ORDER BY gdp_per_capita) AS quartile
    FROM v_country_year
    WHERE year = 2022 AND gdp_per_capita IS NOT NULL AND energy_per_capita_kwh IS NOT NULL
)
SELECT quartile,
       COUNT(*)                              AS countries,
       ROUND(MIN(gdp_per_capita))            AS min_gdp_per_capita,
       ROUND(MAX(gdp_per_capita))            AS max_gdp_per_capita,
       ROUND(AVG(energy_per_capita_kwh))     AS avg_kwh_per_person
FROM q
GROUP BY quartile
ORDER BY quartile;

-- QUERY: income_energy_correlation_2022
-- Spearman rank correlation between GDP per person and energy per person:
-- rank countries on each measure, then compare the ranks.
-- 1 = perfectly matched rankings; 0 = no relationship.
WITH x AS (
    SELECT gdp_per_capita, energy_per_capita_kwh
    FROM v_country_year
    WHERE year = 2022 AND gdp_per_capita > 0 AND energy_per_capita_kwh > 0
),
r AS (
    SELECT ROW_NUMBER() OVER (ORDER BY gdp_per_capita)        AS rank_gdp,
           ROW_NUMBER() OVER (ORDER BY energy_per_capita_kwh) AS rank_energy
    FROM x
)
SELECT
    COUNT(*)                                                       AS countries,
    ROUND(1 - 6.0 * SUM((rank_gdp - rank_energy) * (rank_gdp - rank_energy))
              / (COUNT(*) * (COUNT(*) * COUNT(*) - 1.0)), 3)       AS spearman_rho
FROM r;


-- =====================================================================
-- 08_energy_intensity.sql
-- Energy intensity = energy used per dollar of GDP (kWh per international-$).
-- A falling value means an economy produces more output per unit of energy.
-- =====================================================================

-- QUERY: intensity_trend
-- Energy intensity of the countries with both measures, summed (fixed panel of
-- countries reporting in 1990 and 2022).
WITH panel AS (
    SELECT iso_code FROM v_country_year
    WHERE year IN (1990, 2022) AND energy_twh > 0 AND gdp > 0
    GROUP BY iso_code HAVING COUNT(*) = 2
)
SELECT year,
       COUNT(*)                                  AS countries,
       ROUND(SUM(energy_twh) * 1e9 / SUM(gdp), 3) AS kwh_per_dollar
FROM v_country_year
WHERE iso_code IN (SELECT iso_code FROM panel)
  AND year IN (1990, 1995, 2000, 2005, 2010, 2015, 2020, 2022)
GROUP BY year
ORDER BY year;

-- QUERY: intensity_change_largest_economies
-- 1990 vs 2022 for the 15 largest economies (by 2022 GDP).
WITH big AS (
    SELECT iso_code FROM v_country_year
    WHERE year = 2022 AND gdp IS NOT NULL AND energy_twh IS NOT NULL
    ORDER BY gdp DESC LIMIT 15
)
SELECT
    b.country_name,
    ROUND(a.energy_per_gdp_kwh, 3)                                AS kwh_per_dollar_1990,
    ROUND(b.energy_per_gdp_kwh, 3)                                AS kwh_per_dollar_2022,
    ROUND((b.energy_per_gdp_kwh / a.energy_per_gdp_kwh - 1) * 100) AS pct_change
FROM v_country_year a
JOIN v_country_year b ON b.iso_code = a.iso_code AND b.year = 2022
WHERE a.year = 1990 AND a.iso_code IN (SELECT iso_code FROM big)
ORDER BY pct_change;