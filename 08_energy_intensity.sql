-- =====================================================================
-- 08_energy_intensity.sql
-- Energy intensity = energy used per dollar of GDP (kWh per international-$).
-- A falling value means an economy produces more output per unit of energy.
-- =====================================================================

-- @query: intensity_trend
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

-- @query: intensity_change_largest_economies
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
