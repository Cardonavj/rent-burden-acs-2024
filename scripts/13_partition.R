# =====================================================================
# Phase 4 - the train / test partition for the predictive arm, and the
# majority-class baseline every model is judged against.
#
#   source("scripts/13_partition.R")
#
# Runs in well under a minute. Nothing here is fitted; this only fixes
# the split so that scripts 14 onward all score on the same held-out
# households, and establishes the number a model has to beat.
#
# The inferential models are NOT affected: they stay fitted on the full
# sample under the survey design, as the proposal says.
# =====================================================================

library(readr)

source(file.path("scripts", "_predictive_metrics.R"))

# If an earlier run died part-way, its sink is still open and would nest.
while (sink.number() > 0) sink()

con <- file(file.path("output", "predictive_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

stamp("R ", as.character(getRversion()), " on ", R.version$platform)
for (p in c("rpart", "nnet", "MASS")) {
  ok <- requireNamespace(p, quietly = TRUE)
  cat(sprintf("  package %-6s %s\n", p,
      if (ok) paste("available,", as.character(packageVersion(p))) else "MISSING"))
}

# ---- read only what the predictive arm needs ------------------------
# The 80 replicate weights are deliberately left out: they serve the
# inferential arm, and dropping them makes this file quick to read.
stamp("reading data/processed/renters_analysis.csv.gz")
want <- c("SERIALNO", "WGTP", "GRPIP", "BURDEN3", "GRPIP_TOPCODED",
          "LOG_HINCP", "EMPLOY", "AGE_BAND", "HHTYPE", "HH_SIZE",
          "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")

d <- read_csv(file.path("data", "processed", "renters_analysis.csv.gz"),
              col_select = tidyselect::all_of(want),
              col_types = cols(SERIALNO = col_character(), .default = col_guess()),
              progress = FALSE)
stamp("read ", format(nrow(d), big.mark = ","), " rows")

# ---- the analytic sample and the factor levels ----------------------
# Levels are spelled out rather than inferred. Sorting these labels
# alphabetically puts "Severely burdened" before "Burdened", which would
# silently invert the top two categories of an ordinal outcome.
lv <- c("Not burdened (<30%)", "Burdened (30-49%)", "Severely burdened (>=50%)")
unexpected <- setdiff(na.omit(unique(d$BURDEN3)), lv)
if (length(unexpected)) stop("unexpected BURDEN3 level(s): ", paste(unexpected, collapse = " | "))
d$BURDEN3 <- factor(d$BURDEN3, levels = lv, ordered = TRUE)
cat("\nBURDEN3 order: ", paste(lv, collapse = "  <  "), "\n")

# Reference categories as stated in the proposal, so the predictive
# proportional odds model is directly comparable to the inferential one.
d$AGE_GRP     <- relevel(factor(as.character(d$AGE_BAND)),    ref = "25-34")
d$EMPLOY      <- relevel(factor(d$EMPLOY),                    ref = "Employed")
d$HHTYPE      <- relevel(factor(d$HHTYPE),                    ref = "Married couple")
d$STRUCTURE   <- relevel(factor(d$STRUCTURE),                 ref = "1-unit")
d$RACE_ETH    <- relevel(factor(d$RACE_ETH),                  ref = "White, non-Hispanic")
d$REGION_NAME <- relevel(factor(d$REGION_NAME),               ref = "South")
d$EDUC        <- relevel(factor(d$EDUC, levels = c(
                   "Less than high school", "High school / GED",
                   "Some college / associate", "Bachelor's degree",
                   "Graduate / professional")),               ref = "High school / GED")

cat("\nreference categories\n")
for (v in c("AGE_GRP","EMPLOY","HHTYPE","STRUCTURE","RACE_ETH","REGION_NAME","EDUC"))
  cat(sprintf("  %-12s %s\n", v, levels(d[[v]])[1]))

an <- d[!is.na(d$BURDEN3) & !is.na(d$WGTP) & d$WGTP > 0, ]
stamp("analytic sample: ", format(nrow(an), big.mark = ","), " records, ",
      format(round(sum(an$WGTP)), big.mark = ","), " households")

# ---- stratified 70 / 30 split, fixed seed ---------------------------
set.seed(599)
an$SET <- NA_character_
for (l in lv) {
  idx <- which(an$BURDEN3 == l)
  tr  <- sample(idx, size = floor(0.70 * length(idx)))
  an$SET[idx] <- "test"; an$SET[tr] <- "train"
}
an$SET <- factor(an$SET, levels = c("train", "test"))

cat("\n=== partition ===\n")
chk <- do.call(rbind, lapply(levels(an$SET), function(s) {
  z <- an[an$SET == s, ]
  sh <- tapply(z$WGTP, z$BURDEN3, sum) / sum(z$WGTP)
  data.frame(set = s, records = nrow(z), households = round(sum(z$WGTP)),
             not_burdened = round(sh[[1]], 4),
             burdened     = round(sh[[2]], 4),
             severe       = round(sh[[3]], 4))
}))
print(chk, row.names = FALSE)
cat("\nStratification holds if the three shares match across train and test.\n")

saveRDS(an[, c("SERIALNO", "SET")], file.path("data", "processed", "partition.rds"))
saveRDS(an, file.path("data", "processed", "predictive_data.rds"))
stamp("saved data/processed/partition.rds and predictive_data.rds")

# ---- the baseline: predict the largest category for everyone --------
te <- an[an$SET == "test", ]
majority <- names(which.max(tapply(te$WGTP, te$BURDEN3, sum)))
cat("\nlargest category by weight: ", majority, "\n")

baseline <- score_model(te$BURDEN3, rep(majority, nrow(te)), te$WGTP,
                    "BASELINE - predict the largest category for every household")
print_score(baseline)
saveRDS(baseline, file.path("output", "score_baseline.rds"))

cat("\nA model earns its place by beating accuracy ",
    sprintf("%.4f", baseline$accuracy),
    " and a weighted kappa of 0.\n", sep = "")
stamp("DONE")
sink(); close(con)
cat("\nFinished. Log in output/predictive_log.txt\n")
