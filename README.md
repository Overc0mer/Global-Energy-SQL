# Global Energy Consumption and Production Analysis (SQL)

An independent SQL analysis of how countries produce and consume energy, and how energy use is related to population and economic growth. This was built using the Our World in Data (OWID) energy dataset spanning 218 countries and territories from 1965–2024.

**Key Questions**

1. How has world energy use grown relative to the population?
2. Who consumes the most energy, in total and per person, and how unequal is access?
3. Which countries produce more fossil energy than they use, and which depend on imports?
4. Has energy use kept pace with economic growth, or have economies become more efficient?

**Tools:** SQLite, SQL (CTEs, window functions, conditional aggregation, self-joins, views). Runs in DB Browser for SQLite or from two small Python scripts.

---

## Key findings

**1. Energy use outpaced population growth.** Global primary energy consumption rose from 43,360 TWh in 1965 to 176,737 TWh in 2024, a fourfold increase. Population grew 2.45x over the same period, with energy use per person rising 67% (13,003 → 21,654 kWh).

**2. Asia now accounts for the majority of global energy demand.** Asia's share of world consumption rose from 12.4% in 1965 to 55.4% in 2024. Europe's share fell from 44.5% to 16.6% and North America's from 37.9% to 19.1%. China alone accounted for 27.5% of all country-level consumption in 2023, and its use has grown nearly sixfold since 1990.

**3. Energy use closely follows income.** Across 165 countries in 2022, the rank correlation between GDP per person and energy use per person is 0.94. Countries in the top income quartile use an average of 64,547 kWh per person, 37 times the bottom quartile's amount of 1,732. High-income countries hold 17.5% of the world's population but account for 46.3% of global energy use.

**4. Economies have grown faster than their energy use.** Across 156 countries with complete data, GDP rose 204% between 1990 and 2022, while energy use rose 77% and population 50%. Energy used per dollar of GDP (energy intensity) fell 42%, indicating a significant improvement in energy efficiency. 

| Pattern, 1990–2022 | Countries | Share of 2022 energy use |
|---|---:|---:|
| Absolute decoupling (GDP up, energy down) | 27 | 17.3% |
| Relative decoupling (energy grew slower than GDP) | 86 | 79.0% |
| Energy grew faster than GDP | 39 | 2.7% |
| GDP fell | 4 | 0.9% |

Germany, the United Kingdom, France, Italy and Japan all experienced cumulative economic growth while using less energy than in 1990. The United States has also experienced absolute decoupling since 2007, with energy use remaining below its peak despite substantial economic expansion. 

**5. Fossil energy production is concentrated, and the biggest consumers are importers.** Of the 79 countries with detailed fuel data in 2024, 24 produce more fossil energy than they consume. Russia has the largest surplus (7,013 TWh) and Norway produces 14 times what it uses. China has the largest deficit (7,702 TWh), producing 80% of what it consumes, followed by India, Japan and South Korea.

**6. The U.S. went from energy import dependence to becoming energy independent.** The U.S. fossil energy deficit peaked in 2005, when production covered 64% of consumption. The country became a net producer again in 2019 and produced 110% of its fossil consumption in 2024. The United Kingdom moved the other way: from a net exporter in the 1980s and 1990s to being heavily dependent on imports in 2024.

All figures come from the query outputs in [`results/`](results/).

---

## Data

| | |
|---|---|
| Source | [Our World in Data, energy-data](https://github.com/owid/energy-data) (`owid-energy-data.csv`, included in `data/`) |
| Underlying sources | Energy Institute *Statistical Review of World Energy* (2025), U.S. EIA International Energy Data (2025), Maddison Project Database 2023 (GDP), OWID population series |
| Units | Energy in terawatt-hours (TWh); GDP in international-$ at 2011 prices |
| License | CC BY 4.0 (Our World in Data) |

**Coverage limits that shape the analysis** (see `sql/03_data_quality.sql`):

- **Consumption** covers all 218 countries through 2023; 2024 covers 79. Country rankings therefore use 2023.
- **GDP** ends in 2022, so growth comparisons use 1990–2022.
- **Fossil production** covers about 216 countries through 2016 but only the ~73 countries the Energy Institute lists separately after that. The production-vs-consumption analysis uses the 79 countries with detailed fuel data.
- **The Soviet Union** appears only as a bloc before 1991, with no country rows. Country-level comparisons over time therefore start in 1990; world and continent totals (which include it) go back to 1965.

---

## Project structure

```
global-energy-sql/
├── data/
│   ├── owid-energy-data.csv          raw dataset (23,377 rows x 130 columns)
│   └── owid-energy-codebook.csv      column definitions and sources
├── sql/
│   ├── 01_schema.sql                 clean tables with keys and constraints
│   ├── 02_transform.sql              staging -> clean tables; derived-metrics view
│   ├── 03_data_quality.sql           coverage checks and validation
│   ├── 04_global_trends.sql          world growth, income groups, continents
│   ├── 05_country_rankings.sql       top consumers, per-capita extremes, concentration
│   ├── 06_production_vs_consumption.sql   fossil self-sufficiency
│   ├── 07_growth_population_gdp.sql  growth rates, decoupling, income vs energy
│   └── 08_energy_intensity.sql       energy per dollar of GDP
├── db_browser/
│   ├── 01_setup.sql                  paste-and-run setup for DB Browser for SQLite
│   └── 02_analysis_queries.sql       all analysis queries in one file
├── results/                          CSV output of every query
├── load_data.py                      loads the CSV and builds energy.db
└── run_analysis.py                   runs every query and writes results/
```

## How to run

**Option A: DB Browser for SQLite (no code setup)**

1. *File > New Database*, save as `energy.db`, and cancel the table editor that opens.
2. *File > Import > Table from CSV file*, choose `data/owid-energy-data.csv`, name the table `raw_import`, keep "Column names in first line" checked, and click OK.
3. In the *Execute SQL* tab, paste `db_browser/01_setup.sql`, press **F5**, then **Ctrl+S** to save. The last result should read 220 countries, 11 regions and 11,195 country-years.
4. Paste `db_browser/02_analysis_queries.sql`, highlight any one query, and press **Ctrl+Enter** to run it.

**Option B: Python (standard library only)**

```bash
python load_data.py      # builds energy.db: staging table + clean tables + view
python run_analysis.py   # runs sql/03-08, prints results, writes results/*.csv
```

## Database design

```
raw_energy        staging copy of the CSV, unchanged (empty cells -> NULL, not 0)
countries         iso_code (PK), country_name              -- 220 rows
regions           region_name (PK), region_type             -- World, continents, income groups
country_energy    (iso_code, year) PK, FK -> countries      -- 1965-2024
region_energy     (region_name, year) PK, FK -> regions
v_country_year    view: per-capita, per-GDP and fossil-production metrics derived in SQL
```

Aggregates such as "Europe (EI)" or "OPEC (EIA)" are kept out of the country table so they can't be double-counted in country totals.

## Methods and assumptions

- **Per-capita and per-GDP metrics** are calculated in the `v_country_year` view (1 TWh = 10⁹ kWh) rather than taken from OWID's precomputed columns. As a check, the calculated per-capita values match OWID's to within 1% for 10,070 of 10,120 country-years. The 50 exceptions are Niue, Saint Helena and one Bhutan year, where populations of a few thousand people make small rounding differences matter.
- **Fossil production** = coal + oil + gas production. When a country reports at least one fuel, an unreported fuel counts as zero.
- **Self-sufficiency ratio** = fossil production ÷ fossil consumption. For the 26 covered countries (such as France and the Philippines) whose output is too small for the Energy Institute to list separately, production is set to zero, so their ratios are lower bounds. They are flagged with `production_reported = 0`.
- **Growth** is measured as total percentage change from 1990 to 2022. Aggregate comparisons use a fixed set of countries with data in both years, so totals compare like with like.
- **Income vs energy** uses a Spearman rank correlation, computed with window functions, so the query needs no math extensions.
- **Decoupling categories:** *absolute* = GDP rose while energy use fell. *Relative* = both rose but energy rose more slowly.
- **Per-capita rankings** exclude countries under 1 million people.

## Limitations

- Fossil production vs consumption measures energy balance, not trade. A ratio above 1 indicates surplus production, but the dataset does not record actual exports or imports.
- GDP is measured in 2011 international dollars (purchasing power parity), which favors cross-country comparison over market-exchange-rate comparisons.
- Correlation between income and energy use does not establish which causes which.
