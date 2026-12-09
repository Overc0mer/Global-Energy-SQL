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

-- @query: self_sufficiency_2024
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

-- @query: self_sufficiency_categories_2024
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

-- @query: self_sufficiency_over_time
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

-- @query: us_turnaround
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

-- @query: top_producers_share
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
