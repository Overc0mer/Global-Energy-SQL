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
