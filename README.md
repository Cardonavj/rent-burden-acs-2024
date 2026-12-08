# Housing Cost Burden Among U.S. Renter Households

Analysis of housing cost burden among United States renter households using
2024 American Community Survey Public Use Microdata Sample (PUMS) one-year
data. DATA 599 capstone, M.S. Data Science, Central Connecticut State
University.

**Author:** Jorge Cardona
**Advisor:** Dr. Gurbakhshash Singh · **Second reader:** Prof. Roger Bilisoly

The full write-up is in [`docs/`](docs/). An interactive dashboard of the
descriptive findings is in [`docs/index.html`](docs/index.html).

---

## Headline findings

Of an estimated 42.9 million renter households with a computable
rent-to-income ratio:

| | Share | Households |
|---|---:|---:|
| Not burdened (under 30% of income in rent) | 47.9% | 20.6 M |
| Cost burdened (30–49%) | 25.8% | 11.1 M |
| Severely burdened (50% or more) | 26.3% | 11.3 M |

Once household income is held constant, census region and structure type are
the characteristics most strongly associated with burden severity. Three model
forms — a proportional odds model, an ordinal decision tree, and an ordinal
neural network — all reach approximately 69% weighted accuracy on a held-out
partition, within 0.62 percentage points of one another. Design-based intervals
from the replicate weights show those gaps are real but small; the flexible
models' substantial advantage is a 42% reduction in two-category errors.

---

## Universe definition

A household enters the analytic sample when **all** of the following hold:

1. `TYPEHUGQ == 1` — a housing unit, not group quarters.
2. `WGTP > 0` — drops group-quarters placeholder records.
3. `TEN == 3` — rented for cash rent. `TEN == 4`, "occupied without payment of
   rent", is **excluded**, since no rent-to-income ratio exists for it.
4. `GRPIP` is not missing. `GRPIP` is undefined when household income is zero
   or negative, which removes 958,242 households. Sensitivity analysis **S3**
   reinstates them under the convention that treats them as severely burdened.
5. A householder record matches from the person file (`RELSHIPP == 20`), which
   supplies the householder's education, employment status and sex.

This gives **329,492 unweighted records**, representing **42,880,913**
households. Including the S3 households gives a base of 43,839,155; a further
326 households have `GRPIP` missing for reasons unrelated to income and remain
excluded, for 43,839,481 cash-rent renter households in total.

## The outcome

`BURDEN3`, an ordered three-level factor built from `GRPIP` (gross rent as a
percentage of household income):

| Level | Condition |
|---|---|
| `Not burdened (<30%)` | `GRPIP < 30` |
| `Burdened (30-49%)` | `30 <= GRPIP < 50` |
| `Severely burdened (>=50%)` | `GRPIP >= 50` |

`GRPIP` is **topcoded at 101**, affecting 32,150 records (10.0% by weight). The
ordinal specification makes this harmless, since every topcoded household falls
unambiguously in the highest category; treating `GRPIP` as continuous would be
misspecified. Sensitivity analysis **S2** refits with these households removed.

The 30% and 50% thresholds come from federal housing policy, not from these
data. Sensitivity analysis **S1** refits at 25% and 45%; 22 of 30 coefficients
move by less than 4% and none changes sign.

## Survey design

The ACS is a weighted probability sample. Two consequences are handled
explicitly, and getting either wrong invalidates every standard error:

```r
des <- svrepdesign(
  data       = dat,
  weights    = ~WGTP,              # housing unit weight; unit of analysis
  repweights = "WGTP[0-9]+",       # WGTP1 ... WGTP80
  type       = "JK1",
  scale      = 4 / 80,             # Successive Difference Replication
  rscales    = rep(1, 80),
  mse        = TRUE,
  compress   = TRUE)
```

**The design object is built on the full renter file, and the analytic sample
is obtained afterwards by `subset()`-ing the design object.** Filtering the data
frame first would discard records the replicate weights require and would bias
standard errors downward.

The design carries 79 degrees of freedom, not the sample size. Design-adjusted
Wald tests deduct the parameters estimated, giving denominator degrees of
freedom of 56 for the household block and 49 for the full model. This is
why likelihood-ratio tests and AIC are unavailable: the quantity maximized
under replicate weighting is a pseudo-likelihood, so design-adjusted Wald tests
(`regTermTest`) are used instead.

## Derived variables

| Variable | Built from | Notes |
|---|---|---|
| `BURDEN3` | `GRPIP` | ordered factor, 3 levels |
| `HINCP_ADJ` | `HINCP`, `ADJINC` | inflation-adjusted to 2024 dollars |
| `LOG_HINCP` | `HINCP_ADJ` | natural log; control only, **not interpreted** |
| `AGE_BAND` / `AGE_GRP` | `HHLDRAGEP` | 15-24, 25-34, 35-44, 45-54, 55-64, 65+ |
| `RACE_ETH` | `HHLDRRAC1P`, `HHLDRHISP` | Hispanic takes precedence over race |
| `EDUC` | `SCHL` (person file) | 5 levels, ref. High school / GED |
| `EMPLOY` | `ESR` (person file) | Employed / Unemployed / Not in labor force |
| `HHTYPE` | `HHT` | ref. Married couple |
| `STRUCTURE` | `BLD` | 1-unit, 2-4, 5-19, 20+, Mobile home / other |
| `REGION_NAME` | `REGION` | Northeast, Midwest, South, West |

Household income is the **denominator of the outcome**, so its coefficient is
partly definitional and is never interpreted substantively. Gross rent, the
numerator, is excluded from the predictor set entirely. Predictive performance
is reported both with and without income for the same reason.

---

## Reproducing the analysis

### 1. Get the data

Download the 2024 ACS 1-year PUMS housing and person files from the Census
Bureau and place them in `data/raw/`:

- <https://www2.census.gov/programs-surveys/acs/data/pums/2024/1-Year/csv_hus.zip>
- <https://www2.census.gov/programs-surveys/acs/data/pums/2024/1-Year/csv_pus.zip>

They are not in this repository: together they are several gigabytes and are
freely available at the links above.

### 2. Python preparation

```bash
python3 scripts/00_profile_housing.py
python3 scripts/01_extract_renters.py
python3 scripts/02_extract_householders.py
python3 scripts/03_build_analysis_file.py
python3 scripts/04_export_for_r.py
python3 scripts/06_eda_figures.py
python3 scripts/08_codebook.py
```

### 3. R pipeline

Open `DATA599.Rproj` first so the working directory is the project root, then:

```r
source("run_all.R")
```

Roughly five hours, dominated by `svyolr()` refitting once per replicate
weight. Each long step writes to disk as it finishes, so a crash does not lose
completed work. Re-running is **not** safe from the top — only step 09 checks
for saved output and skips it. After a failure, comment out the steps that
already finished.

### 4. Figures and dashboard

```bash
python3 scripts/12_forest_plot.py
python3 scripts/19_predictive_figures.py
python3 scripts/21_build_dashboard.py
python3 scripts/23_state_map.py
```

## Script index

| Script | Phase | Does |
|---|---|---|
| `00`–`04` | 2 | Universe definition, householder merge, derived variables, export |
| `05`, `05b` | 4 | Replicate-weight survey design |
| `06` | 3 | Exploratory figures |
| `07`, `07b` | 5 | Proportional odds models, nested sequence |
| `08` | 2 | Codebook |
| `09` | 5–6 | Overnight fits, Wald tests, proportional odds check |
| `10` | 5 | Call repair, refit with interpretable age contrasts |
| `11` | 6 | Collinearity diagnostics, sensitivity analysis S1 |
| `12` | 5 | Forest plot |
| `13` | 4 | Stratified 70/30 partition, seed 599 |
| `14`, `14b` | 5 | Predictive POM, probability ceiling diagnostic |
| `15` | 5 | Frank & Hall ordinal trees |
| `16` | 5 | Cheng ordinal neural network |
| `17` | 6 | Sensitivity analyses S2 and S3 |
| `18` | 6 | Export result tables |
| `19` | 6 | Predictive comparison figures |
| `22` | 6 | Replicate-weight intervals for the predictive metrics |
| `23` | 3 | State tile map (Figure 5.9) |
| `20` | 7 | Dashboard estimates with design-based standard errors |
| `21` | 7 | Build the dashboard |
| `_predictive_metrics.R` | — | Shared weighted scoring functions |

## Methods

- Ordinal decomposition for the tree follows Frank, E., & Hall, M. (2001),
  *A Simple Approach to Ordinal Classification*.
- The neural network follows Cheng, J. (2007), *A Neural Network Approach to
  Ordinal Regression*, using cumulative targets and independent sigmoid outputs.
- Weighted kappa follows Cohen, J. (1968), with linear and quadratic agreement
  weights fixed before any model was fitted, and standard errors as in
  Fleiss, Cohen & Everitt (1969).

## What this analysis does not establish

The ACS is cross-sectional, so nothing here establishes causal direction.
Geography is measured only at the level of the four census regions, which is
the most consequential limitation of the design: severe burden ranges from
15.6% to 32.4% across states but only 23.8% to 27.3% across regions. The
education result in particular is exposed to this. See Section 8 of the
write-up.

## License

Code released under the [MIT License](LICENSE). ACS PUMS data are in the public
domain, courtesy of the U.S. Census Bureau.
