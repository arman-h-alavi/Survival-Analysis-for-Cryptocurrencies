# Survival Analysis of Cryptocurrencies

### Kaplan-Meier estimates of cryptocurrency lifetimes under alternative failure definitions

![R](https://img.shields.io/badge/R-survival%20%7C%20ggplot2-276DC3?logo=r&logoColor=white)
![Python](https://img.shields.io/badge/Python-data%20collection-3776AB?logo=python&logoColor=white)
![Scope](https://img.shields.io/badge/scope-descriptive%20only-lightgrey)

This repository holds the data-collection code, the analysis scripts and the derived results behind a Kaplan-Meier study of 2,500 cryptocurrencies listed on CoinGecko. The study asks one narrow question. How long do coins in this sample stay market-active, and how much does the answer move when "dead" is defined differently?

It moves a lot. Median lifetimes range from about 2,100 days to "not reached", depending on the volume threshold, the inactivity window and one data-handling rule. The sections below show how.

## Contents

1. [Scope](#scope)
2. [Data](#data)
3. [Failure definition](#failure-definition)
4. [Method](#method)
5. [Results](#results)
6. [Repository contents](#repository-contents)
7. [Reproducing the analysis](#reproducing-the-analysis)
8. [Limitations](#limitations)
9. [Data availability](#data-availability)
10. [References](#references)

## Scope

Everything here is descriptive. The repository contains no regression model, no hazard ratios and no causal claims. The estimates describe the 2,497 sampled coins, they depend on the failure definition, and they should not be read as lifetimes of all cryptocurrencies ever issued (Kaplan & Meier, 1958; Kalbfleisch & Prentice, 2002).

## Data

Daily price, market capitalisation and total volume come from CoinGecko, one CSV per coin, collected with `CoinGecko_Crawler.py`. The final sample is 2,500 coins. All were listed as active on CoinGecko when the crawler ran.

| Item | Value |
|---|---|
| Coins in the sample | 2,500 |
| Coins entering estimation | 2,497 |
| Coins with at least one gap in the daily series | 1,023 |
| Missing calendar days, all coins | 77,355 |
| Series ending before 1 May 2025 | 15 |
| Single-day series (excluded, no positive time) | 3 |

Some coins could not be downloaded. The crawler log (`skipped_coins.log`) records 174 distinct skipped IDs: 169 returned HTTP 404 on the chart export, two HTTP 403, two HTTP 429 (rate limit) and one was "coin not found". None of them is in the final sample. The 403 and 429 responses are access failures, not evidence of delisting. How many coins were drawn in total was never recorded, and this repository does not estimate it.

The time origin of each coin is its first available daily observation. For 51 coins the volume on that day is zero, and 38 coins never record a non-zero volume. The origin is therefore the first row of the file, not the first day of trading. A check with the origin moved to the first non-zero volume is reported below.

## Failure definition

A coin **fails** when its series ends inside an unbroken run of at least W calendar days with daily volume below a threshold. A coin that dips below the threshold and later recovers is not a failure. The **event time** is the first day of that final run plus (W - 1) days, measured from the origin. Every coin that does not fail is **censored** at the last day of its own series.

The grid crosses three thresholds ($500, $1,000, $1,500) with two windows (90 and 180 days). The headline case is **$1,000 / 90 days**. It keeps continuity with the earlier version of the study, sits at the centre of the grid, and has an estimable median with a full confidence interval. Absolute inactivity windows in the literature run from several weeks (Będowska-Sójka et al., 2026) to a year or more (Konuk & Güvenir, 2025), and volume-based failure rules are common in the cryptocurrency failure literature (Gandal et al., 2021; Ma et al., 2022).

**Missing days.** The CoinGecko export has no row for some calendar days. Two rules are applied.

- `fill` (primary): a missing day counts as a low-volume day.
- `break` (sensitivity): a missing day interrupts the run.

The primary rule rests on the data. Next to a gap, 92 to 95 percent of the adjacent daily volumes fall below $1,000, against 29 percent of all coin-days, so a missing row mostly marks a day without recorded trading. The choice is not cosmetic. It changes the number of failures several-fold.

## Method

Survival curves are Kaplan-Meier product-limit estimates (Kaplan & Meier, 1958). Confidence intervals use the log-log transformation, which keeps the limits inside [0, 1] (Kalbfleisch & Prentice, 2002). The median is the first time at which the estimated survival function falls to 0.5 or below. Where the curve never gets there, the table says "not reached" and reports the lower limit only. All estimation is done with the `survival` package in R (Therneau, 2024) and the figures with `ggplot2` (Wickham, 2016).

## Results

### Headline estimate ($1,000 / 90 days / fill)

Of 2,497 coins, 461 fail and 2,036 are censored. The estimated median lifetime is **2,377 days** (95% CI 1,994 to 2,687).

| Years since origin | Survival probability | 95% CI |
|---|---|---|
| 1 | 0.882 | 0.866 to 0.896 |
| 2 | 0.794 | 0.771 to 0.814 |
| 3 | 0.737 | 0.711 to 0.762 |
| 5 | 0.579 | 0.537 to 0.618 |

The raw observed times look much shorter than the median: 391 days for failed coins (range 89 to 4,041) and 382.5 days for censored coins (range 2 to 4,417). The two quantities answer different questions. Observed times of censored coins are truncated by the end of follow-up, and 1,511 of the 2,497 coins (60.5%) were first observed in 2024 or 2025. Averages of observed times must not be read as lifetimes.

![Headline Kaplan-Meier curve](km_headline_curve.png)

![Observed times by status](km_primary_histogram.png)

### Six failure definitions

Fill rule, n = 2,497.

| Threshold | Window (days) | Failed | Censored | Median days (95% CI) | S(1 yr) | S(3 yr) | S(5 yr) |
|---|---|---|---|---|---|---|---|
| $500 | 90 | 338 | 2,159 | 3,423 (2,584 to not reached) | 0.922 | 0.801 | 0.665 |
| $500 | 180 | 134 | 2,363 | not reached (lower limit 3,919) | 0.968 | 0.913 | 0.841 |
| **$1,000** | **90** | **461** | **2,036** | **2,377 (1,994 to 2,687)** | **0.882** | **0.737** | **0.579** |
| $1,000 | 180 | 191 | 2,306 | not reached (lower limit 3,382) | 0.961 | 0.873 | 0.773 |
| $1,500 | 90 | 523 | 1,974 | 2,097 (1,779 to 2,448) | 0.859 | 0.702 | 0.539 |
| $1,500 | 180 | 231 | 2,266 | 3,630 (3,275 to not reached) | 0.950 | 0.845 | 0.739 |

Failure counts range from 134 to 523 across the grid. The 180-day windows rarely reach a median. Full tables with confidence intervals at 1, 2, 3 and 5 years are in `km_grid_results.csv`.

![Kaplan-Meier curves for the six definitions](km_grid_curves.png)

### Sensitivity to the missing-day rule

Under `break`, a gap interrupts the run, and failures drop sharply.

| Threshold | Window (days) | Failed (fill) | Failed (break) | S(5 yr), break |
|---|---|---|---|---|
| $500 | 90 | 338 | 86 | 0.905 |
| $500 | 180 | 134 | 51 | 0.955 |
| $1,000 | 90 | 461 | 110 | 0.873 |
| $1,000 | 180 | 191 | 56 | 0.940 |
| $1,500 | 90 | 523 | 121 | 0.864 |
| $1,500 | 180 | 231 | 61 | 0.939 |

No median is reached under `break` in any of the six cases. Anyone comparing these numbers with other studies has to know how that study treated gaps.

### Robustness of the headline estimate

| Check | n | Failed | Median days (95% CI) | S(1 yr) | S(3 yr) | S(5 yr) |
|---|---|---|---|---|---|---|
| Headline (censor at each coin's last day) | 2,497 | 461 | 2,377 (1,994 to 2,687) | 0.882 | 0.737 | 0.579 |
| Censor all coins at 3 June 2025 | 2,500 | 461 | 2,443 (2,042 to 2,687) | 0.882 | 0.739 | 0.581 |
| Exclude series ending before 1 May 2025 | 2,482 | 458 | 2,377 (1,994 to 2,687) | 0.883 | 0.738 | 0.579 |
| Origin at first non-zero volume | 2,459 | 427 | 2,377 (2,042 to 2,879) | 0.896 | 0.749 | 0.587 |

The headline estimate barely moves under these choices. The check on the censoring date, the exclusion of early-ending series and the shift of the origin all stay within a few percentage points on the survival probabilities.

### Conditional failure probability by interval

The probability of failing within an interval, given survival to its start, for the headline definition. The first three intervals are one year wide and the last spans two years (years 3 to 5), so the last value is not comparable to the others one-for-one. Spread evenly over two years it equals roughly 11 percent per year.

| Interval (days) | At risk at start | Conditional failure probability |
|---|---|---|
| 0 to 365 | 2,497 | 0.118 |
| 365 to 730 | 1,308 | 0.100 |
| 730 to 1,095 | 695 | 0.071 |
| 1,095 to 1,825 | 502 | 0.215 |

The same table for all six definitions is in `km_lifetable.csv`. Yearly failure probability stays near 10 to 12 percent with a dip in year three. The pattern is flat rather than the steep early decline that a "liability of newness" account would predict (Lansky, 2020). For 90-day and 180-day windows alike, the first year is also mechanically short of failure time: a coin cannot fail before day 89 (or day 179 for a 180-day window).

### Cohorts of first observation (descriptive)

Curves are drawn and probabilities reported only while at least 20 coins remain at risk.

| Cohort | n | Failed | S(1 yr) | S(3 yr) | S(5 yr) |
|---|---|---|---|---|---|
| 2013 to 2021 | 460 | 125 | 0.946 | 0.913 | 0.732 |
| 2022 to 2023 | 526 | 118 | 0.962 | 0.670 | not reported |
| 2024 to 2025 | 1,511 | 218 | 0.776 | not reported | not reported |

Cohorts differ in follow-up length and in how early a 90-day low-volume run can be observed. The comparison is descriptive and carries no causal reading.

![Kaplan-Meier curves by cohort](km_cohort_curves.png)

## Repository contents

| File | Purpose |
|---|---|
| `CoinGecko_Crawler.py` | Downloads each sampled coin's daily history from CoinGecko (pycoingecko, pandas, requests) |
| `km_threshold_grid.R` | Six-definition grid under both gap rules, headline descriptives, data diagnostics, figures |
| `km_extra_checks.R` | Robustness checks, life table, cohort curves |
| `km_grid_results.csv` | Grid estimates: counts, medians, survival probabilities with confidence intervals |
| `km_grid_data_diagnostics.csv` | Sample and gap diagnostics |
| `km_primary_descriptives.csv` | Observed-time descriptives of the headline case by status |
| `km_robustness.csv` | Robustness table |
| `km_lifetable.csv` | Conditional failure probabilities by interval |
| `km_cohort_results.csv` | Cohort estimates |
| `km_grid_per_coin_runs.csv` | Per coin: first and last day, missing days, final low-volume run lengths |
| `km_primary_survival_data.csv` | Coin-level survival time and event indicator, headline case |
| `skipped_coins.log` | Crawler log of skipped coins |
| `km_headline_curve.png`, `km_grid_curves.png`, `km_cohort_curves.png`, `km_primary_histogram.png` | Figures |

## Reproducing the analysis

The raw daily files are not in the repository (see [Data availability](#data-availability)). To run the scripts, place a `volume_data/` folder next to them, with one CSV per coin and the columns `snapped_at`, `price`, `market_cap` and `total_volume`.

1. Install R, then the packages: `install.packages(c("survival", "ggplot2"))`.
2. Set the working directory to the repository folder, or run the scripts from it with `Rscript`. Both scripts take the folder as the base directory and read `volume_data/` from there.
3. Run `km_threshold_grid.R`, then `km_extra_checks.R`. They are independent, and each writes its outputs into the base folder.

A new crawl will not reproduce this sample, because the draw was not logged. To audit the grid without raw files, recompute the failure indicators from `km_grid_per_coin_runs.csv`: a coin fails when its final run (`fill_` or `break_` column for the chosen threshold) is at least W days, with the event time defined above.

## Limitations

- **Sampling frame.** The sample comes from the coins CoinGecko listed as active at crawl time. CoinGecko's documentation states that its coin list returns active coins by default and that coins no longer listed are retrievable only with a paid plan (CoinGecko, 2024). Delisted coins are therefore outside this sample, and failure is probably understated for the population of all issued coins. Delisting and later revival are a known difficulty in this literature (Gandal et al., 2021).
- **Meaning of failure.** Every coin in the sample was still listed when the crawler ran. A failed coin here is one that is economically inactive by the volume rule while still listed.
- **Inference of death.** Failure is inferred from low reported volume. Delisting, abandonment or exit are not observed directly.
- **Definition dependence.** Failure counts and medians change materially with the threshold, the window and the gap rule. No single definition is correct.
- **Young sample.** About 60% of the coins were first observed in 2024 or 2025, so long-horizon estimates rest on a small and older subset.
- **Origin.** The origin is the first row of each file, which is not always the first day of trading.

## Data availability

The raw CoinGecko files (about 150 MB) are not redistributed here, because redistribution rights under the data provider's terms have not been checked. Coin-level derived data sufficient to rebuild every estimate in the grid are included (`km_grid_per_coin_runs.csv`, `km_primary_survival_data.csv`).

## References

Będowska-Sójka, B., Wójcik, P., & Pele, D. T. (2026). Early warning systems for cryptocurrency markets: Predicting 'zombie' assets using machine learning. *The North American Journal of Economics and Finance, 81*, 102543. https://doi.org/10.1016/j.najef.2025.102543

CoinGecko. (2024, April 30). *Added support for inactive coins in /coins/list and historical data endpoints* [API changelog]. https://docs.coingecko.com/changelog/30042024

Gandal, N., Hamrick, J. T., Moore, T., & Vasek, M. (2021). The rise and fall of cryptocurrency coins and tokens. *Decisions in Economics and Finance, 44*(2), 981-1014. https://doi.org/10.1007/s10203-021-00329-8

Kalbfleisch, J. D., & Prentice, R. L. (2002). *The statistical analysis of failure time data* (2nd ed.). Wiley. https://doi.org/10.1002/9781118032985

Kaplan, E. L., & Meier, P. (1958). Nonparametric estimation from incomplete observations. *Journal of the American Statistical Association, 53*(282), 457-481. https://doi.org/10.1080/01621459.1958.10501452

Konuk, D. E., & Güvenir, H. A. (2025). Predicting the risk of death for cryptocurrencies using deep learning. *Journal of Risk and Financial Management, 18*(12), 716. https://doi.org/10.3390/jrfm18120716

Lansky, J. (2020). Cryptocurrency survival analysis. *The Journal of Alternative Investments, 22*(3), 55-64. https://doi.org/10.3905/jai.2019.1.084

Ma, D., Tu, J., & Zhu, Z. (2022). *In search of cryptocurrency failure* (SSRN Scholarly Paper No. 4164139). Social Science Research Network. https://doi.org/10.2139/ssrn.4164139

Therneau, T. M. (2024). *A package for survival analysis in R*. R package. https://CRAN.R-project.org/package=survival

Wickham, H. (2016). *ggplot2: Elegant graphics for data analysis*. Springer. https://ggplot2.tidyverse.org
