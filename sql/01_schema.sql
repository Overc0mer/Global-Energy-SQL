-- =====================================================================
-- 01_schema.sql
-- Clean analysis tables built from the raw OWID staging table.
-- Units: energy in terawatt-hours (TWh); GDP in international-$ (2011 prices,
-- Maddison Project); population in people.
-- =====================================================================

DROP VIEW  IF EXISTS v_country_year;
DROP TABLE IF EXISTS country_energy;
DROP TABLE IF EXISTS region_energy;
DROP TABLE IF EXISTS countries;
DROP TABLE IF EXISTS regions;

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
