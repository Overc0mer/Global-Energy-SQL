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
