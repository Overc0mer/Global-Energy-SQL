-- =====================================================================
-- 07_growth_population_gdp.sql
-- Has energy use grown in step with population and the economy?
-- Window: 1990-2022 (2022 is the last year of the Maddison GDP series).
-- =====================================================================

-- @query: growth_by_country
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

-- @query: growth_pattern_counts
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

-- @query: world_growth_decomposition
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

-- @query: income_quartiles_2022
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

-- @query: income_energy_correlation_2022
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
