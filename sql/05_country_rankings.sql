-- =====================================================================
-- 05_country_rankings.sql
-- Largest consumers in total and per person. 2023 is the latest year with
-- consumption for all 218 countries (2024 covers 79).
-- =====================================================================

-- @query: top_consumers_2023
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

-- @query: concentration_1990_vs_2023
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

-- @query: per_capita_highest_2023
-- Highest per-person use among countries of 1 million+ people.
SELECT
    country_name,
    ROUND(energy_per_capita_kwh)     AS kwh_per_person,
    ROUND(population / 1e6, 1)       AS population_mn
FROM v_country_year
WHERE year = 2023 AND population >= 1e6 AND energy_per_capita_kwh IS NOT NULL
ORDER BY energy_per_capita_kwh DESC
LIMIT 10;

-- @query: per_capita_lowest_2023
SELECT
    country_name,
    ROUND(energy_per_capita_kwh)     AS kwh_per_person,
    ROUND(population / 1e6, 1)       AS population_mn
FROM v_country_year
WHERE year = 2023 AND population >= 1e6 AND energy_per_capita_kwh IS NOT NULL
ORDER BY energy_per_capita_kwh ASC
LIMIT 10;

-- @query: biggest_movers_1990_2023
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
