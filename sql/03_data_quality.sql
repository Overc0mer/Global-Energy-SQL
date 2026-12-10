-- =====================================================================
-- 03_data_quality.sql
-- What the data covers, and where its gaps are, before any analysis.
-- =====================================================================

-- @query: coverage_summary
-- Headline scope of the dataset.
SELECT
    COUNT(DISTINCT CASE WHEN energy_twh IS NOT NULL THEN iso_code END)  AS countries_with_consumption,
    MIN(CASE WHEN energy_twh IS NOT NULL THEN year END)                 AS first_year,
    MAX(CASE WHEN energy_twh IS NOT NULL THEN year END)                 AS last_year,
    COUNT(DISTINCT CASE WHEN gdp IS NOT NULL THEN iso_code END)         AS countries_with_gdp,
    MAX(CASE WHEN gdp IS NOT NULL THEN year END)                        AS last_gdp_year,
    COUNT(DISTINCT CASE WHEN fossil_prod_twh IS NOT NULL THEN iso_code END) AS countries_with_fossil_production
FROM v_country_year;

-- @query: coverage_by_year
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

-- @query: validate_per_capita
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

-- @query: sum_of_countries_vs_world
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
