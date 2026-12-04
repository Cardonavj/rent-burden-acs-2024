# =====================================================================
# Phase 4 (revised) - a LEAN replicate-weight design.
#
# The first design object carried all 116 columns, including character
# keys, and ran to ~1 GB in memory. svyolr() refits 81 times, so that is
# a memory problem. This version keeps ONLY the variables the models use,
# stores the weights as integers, and compresses the replicate matrix.
# =====================================================================

library(survey)
library(readr)
library(dplyr)
library(forcats)

stopifnot(dir.exists("data/processed"))

KEEP <- c("WGTP", paste0("WGTP", 1:80),
          "BURDEN3", "BURDEN_ANY", "BURDEN_SEVERE",
          "GRPIP", "GRPIP_TOPCODED", "ZERO_NEG_INC",
          "LOG_HINCP", "EMPLOY", "AGE_BAND", "HHTYPE", "HH_SIZE",
          "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME", "STATE", "TEN")

dat <- read_csv(file.path("data", "processed", "renters_analysis.csv.gz"),
                col_select = all_of(KEEP),
                col_types = cols(STATE = col_character(),
                                 BURDEN3 = col_character(),
                                 AGE_BAND = col_character(),
                                 .default = col_guess()))

# integer weights: halves the memory of the replicate matrix
for (v in c("WGTP", paste0("WGTP", 1:80))) dat[[v]] <- as.integer(dat[[v]])

dat <- dat %>%
  mutate(
    BURDEN3 = factor(BURDEN3,
      levels = c("Not burdened (<30%)", "Burdened (30-49%)",
                 "Severely burdened (>=50%)"), ordered = TRUE),
    EDUC        = fct_relevel(factor(EDUC), "High school / GED"),
    EMPLOY      = fct_relevel(factor(EMPLOY), "Employed"),
    RACE_ETH    = fct_relevel(factor(RACE_ETH), "White, non-Hispanic"),
    HHTYPE      = fct_relevel(factor(HHTYPE), "Married couple"),
    STRUCTURE   = fct_relevel(factor(STRUCTURE), "1-unit"),
    REGION_NAME = fct_relevel(factor(REGION_NAME), "South"),
    AGE_BAND    = factor(AGE_BAND,
      levels = c("15-24","25-34","35-44","45-54","55-64","65+"), ordered = TRUE)
  )

cat("rows:", nrow(dat), " cols:", ncol(dat), "\n")
cat("data frame size:", format(object.size(dat), units = "MB"), "\n")

des <- svrepdesign(
  data       = dat,
  weights    = ~WGTP,
  repweights = "WGTP[0-9]+",
  type       = "JK1",
  scale      = 4 / 80,
  rscales    = rep(1, 80),
  mse        = TRUE,
  compress   = TRUE          # store the replicate matrix compressed
)

cat("design size:", format(object.size(des), units = "MB"), "\n")
print(des)

saveRDS(des, file.path("data", "processed", "renter_design_lean.rds"),
        compress = FALSE)     # faster to load; disk is cheap
cat("saved data/processed/renter_design_lean.rds\n")

# sanity: must still reproduce the headline estimate
des_an <- subset(des, !is.na(BURDEN3))
print(svytotal(~I(TEN == 3), des))
print(svymean(~BURDEN3, des_an))
