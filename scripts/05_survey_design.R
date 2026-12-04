# =====================================================================
# Phase 4 (Setup) - Complex survey design for the 2024 ACS PUMS renter file
#
# The ACS uses Successive Difference Replication (SDR). Per the 2024 PUMS
# 1-Year User Guide, the variance of an estimate is
#
#       Var(x) = (4/80) * SUM_{r=1..80} ( x_r - x )^2
#
# where x is the estimate using WGTP and x_r uses replicate weight WGTPr.
# In the survey package this is a replicate design with scale = 4/80 and
# rscales = 1 for every replicate.
# =====================================================================

library(survey)
library(srvyr)
library(tidyverse)

# --- working directory check -----------------------------------------
# This script uses paths relative to the project root. If the next line
# errors, your working directory is wrong: open DATA599.Rproj, or run
#   setwd("C:/Users/cardo/Desktop/DATA 599 Capstone")
stopifnot(dir.exists("data/processed"))
cat("working directory OK:", getwd(), "\n")

options(survey.lonely.psu = "adjust")

# ---- 1. read ---------------------------------------------------------
dat <- read_csv(
  file.path("data", "processed", "renters_analysis.csv.gz"),
  col_types = cols(
    SERIALNO = col_character(),
    STATE    = col_character(),
    PUMA     = col_character(),
    BURDEN3  = col_character(),
    AGE_BAND = col_character(),
    .default = col_guess()
  )
)

cat("rows read:", format(nrow(dat), big.mark = ","), "\n")

# ---- 2. factors, with reference levels chosen deliberately -----------
dat <- dat %>%
  mutate(
    # ordered outcome, low -> high burden
    BURDEN3 = factor(
      BURDEN3,
      levels = c("Not burdened (<30%)", "Burdened (30-49%)",
                 "Severely burdened (>=50%)"),
      ordered = TRUE
    ),
    EDUC = fct_relevel(factor(EDUC), "High school / GED"),
    EMPLOY = fct_relevel(factor(EMPLOY), "Employed"),
    RACE_ETH = fct_relevel(factor(RACE_ETH), "White, non-Hispanic"),
    HHTYPE = fct_relevel(factor(HHTYPE), "Married couple"),
    STRUCTURE = fct_relevel(factor(STRUCTURE), "1-unit"),
    AGE_BAND = factor(AGE_BAND,
                      levels = c("15-24","25-34","35-44","45-54","55-64","65+"),
                      ordered = TRUE),
    REGION_NAME = fct_relevel(factor(REGION_NAME), "South")
  )

# ---- 3. replicate-weight design --------------------------------------
# NOTE: build the design on the FULL renter file, then use subset() to
# restrict. Filtering the data frame before svrepdesign() would drop the
# records the replicate weights need and bias the standard errors.
des <- svrepdesign(
  data       = dat,
  weights    = ~WGTP,
  repweights = "WGTP[0-9]+",
  type       = "JK1",
  scale      = 4 / 80,
  rscales    = rep(1, 80),
  mse        = TRUE
)

cat("\ndesign created.\n")
print(des)

# analytic subpopulation: renters with a computable GRPIP
des_an <- subset(des, !is.na(BURDEN3))

# ---- 4. validation ----------------------------------------------------
cat("\n--- weighted renter households (TEN == 3) ---\n")
print(svytotal(~ I(TEN == 3), des))

cat("\n--- burden distribution, weighted, with SDR standard errors ---\n")
bd <- svymean(~ BURDEN3, des_an)
print(bd)
print(confint(bd))

cat("\n--- weighted counts by burden category ---\n")
print(svytotal(~ BURDEN3, des_an))

cat("\n--- share severely burdened, by region ---\n")
print(svyby(~ BURDEN_SEVERE, ~ REGION_NAME, des_an, svymean, na.rm = TRUE))

cat("\n--- median gross rent as % of income ---\n")
print(svyquantile(~ GRPIP, des_an, quantiles = 0.5, ci = TRUE))

# ---- 5. how much of the outcome is censored --------------------------
cat("\n--- share of renters at the GRPIP topcode (101 = '101% or more') ---\n")
print(svymean(~ GRPIP_TOPCODED, des_an))

saveRDS(des, file.path("data", "processed", "renter_design.rds"))
cat("\nsaved design to data/processed/renter_design.rds\n")

sessionInfo()
