-- =====================================================================
-- 04_global_trends.sql
-- How world energy use has grown relative to population.
-- =====================================================================

-- @query: world_by_decade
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

-- @query: income_group_gap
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

-- @query: continent_shares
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
