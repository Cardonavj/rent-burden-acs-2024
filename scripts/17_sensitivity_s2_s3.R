# =====================================================================
# Phase 6 - Sensitivity analyses S2 and S3, the two the proposal
# promises that have not yet been run. S1 (alternative thresholds at
# 25/45) was done by scripts/11_sensitivity_s1.R.
#
#   source("scripts/17_sensitivity_s2_s3.R")
#
# S3 runs first and takes minutes: it only re-estimates the headline
# distribution. S2 is a full svyolr refit under the replicate-weight
# design and takes roughly 40 minutes, the same as S1. Leave it running.
#
# Start from a clean session if you can - the design object is ~270 MB
# and svyolr refits it once per replicate weight.
# =====================================================================

library(survey)

while (sink.number() > 0) sink()
con <- file(file.path("output", "sensitivity_s2_s3_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

LV <- c("Not burdened (<30%)", "Burdened (30-49%)", "Severely burdened (>=50%)")

stamp("loading the replicate-weight design")
des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))
gc()

# =====================================================================
# S3 - zero and negative income reintroduced as severely burdened
# =====================================================================
cat("\n", strrep("=", 66), "\n",
    "S3  Zero and negative income households reintroduced\n",
    strrep("=", 66), "\n", sep = "")

v <- des$variables
n_na   <- sum(is.na(v$BURDEN3))
n_zero <- sum(is.na(v$BURDEN3) & v$ZERO_NEG_INC == 1)
cat("records with no computable GRPIP:        ", n_na, "\n", sep = "")
cat("  of which income is zero or negative:   ", n_zero, "\n", sep = "")
cat("  remaining (GRPIP missing for another reason): ", n_na - n_zero, "\n", sep = "")
cat("These last are left missing: the convention being tested is about\n")
cat("zero income, so it is not applied to them.\n")

des_s3 <- update(des,
  BURDEN3_S3 = factor(
    ifelse(is.na(as.character(BURDEN3)) & ZERO_NEG_INC == 1,
           "Severely burdened (>=50%)", as.character(BURDEN3)),
    levels = LV, ordered = TRUE))

cat("\n--- primary estimate, zero-income households excluded ---\n")
m_primary <- svymean(~BURDEN3, des_an)
print(m_primary)
cat("base: ", format(round(sum(weights(des_an, "sampling"))), big.mark = ","),
    " households, ", format(nrow(des_an$variables), big.mark = ","), " records\n", sep = "")

cat("\n--- S3 estimate, zero-income households counted as severely burdened ---\n")
des_s3_an <- subset(des_s3, !is.na(BURDEN3_S3))
m_s3 <- svymean(~BURDEN3_S3, des_s3_an)
print(m_s3)
cat("base: ", format(round(sum(weights(des_s3_an, "sampling"))), big.mark = ","),
    " households, ", format(nrow(des_s3_an$variables), big.mark = ","), " records\n", sep = "")

s3_tab <- data.frame(
  category   = LV,
  primary    = round(as.numeric(coef(m_primary)), 4),
  s3         = round(as.numeric(coef(m_s3)), 4))
s3_tab$change_pp <- round(100 * (s3_tab$s3 - s3_tab$primary), 2)
cat("\nshares side by side (change in percentage points)\n")
print(s3_tab, row.names = FALSE)
write.csv(s3_tab, file.path("output", "s3_zero_income_comparison.csv"), row.names = FALSE)
stamp("S3 done")

# =====================================================================
# S2 - refit excluding households at the GRPIP topcode
# =====================================================================
cat("\n", strrep("=", 66), "\n",
    "S2  Refit excluding households recorded at the GRPIP topcode\n",
    strrep("=", 66), "\n", sep = "")

n_top <- sum(des_an$variables$GRPIP_TOPCODED == 1, na.rm = TRUE)
cat("records at the topcode: ", n_top, " of ", nrow(des_an$variables),
    sprintf("  (%.1f%% unweighted)", 100 * n_top / nrow(des_an$variables)), "\n", sep = "")
cat("weighted share of renter households at the topcode:\n")
print(svymean(~I(GRPIP_TOPCODED == 1), des_an))

des_s2 <- update(subset(des_an, GRPIP_TOPCODED == 0),
                 AGE_GRP = relevel(factor(as.character(AGE_BAND)), ref = "25-34"))

f <- BURDEN3 ~ LOG_HINCP + EMPLOY + AGE_GRP + HHTYPE + HH_SIZE +
               EDUC + RACE_ETH + STRUCTURE + REGION_NAME

stamp("refitting without the topcoded households (expect ~40 minutes)")
el <- system.time(m_s2 <- svyolr(f, design = des_s2))
stamp("S2 refit done in ", round(el["elapsed"]), " s")
m_s2$call$formula <- f
print(summary(m_s2))
saveRDS(m_s2, file.path("output", "model_s2_no_topcode.rds"))

# ---- side by side with the primary model ----------------------------
m3 <- readRDS(file.path("output", "model3_agegrp.rds"))
or_p <- exp(coef(m3)); or_s <- exp(coef(m_s2))
common <- intersect(names(or_p), names(or_s))
common <- common[!grepl("\\|", common)]   # cutpoints are not odds ratios
cmp <- data.frame(primary = round(or_p[common], 4),
                  s2_no_topcode = round(or_s[common], 4))
cmp$pct_change <- round(100 * (cmp$s2_no_topcode - cmp$primary) / cmp$primary, 1)
cmp <- cmp[order(-abs(cmp$pct_change)), ]
cat("\n=== Odds ratios: primary vs S2, largest movements first ===\n")
print(cmp)
write.csv(cmp, file.path("output", "s2_topcode_comparison.csv"))

cat("\nLargest absolute movement: ",
    sprintf("%.1f%%", max(abs(cmp$pct_change), na.rm = TRUE)),
    " on ", rownames(cmp)[1], "\n", sep = "")
cat("If the movements are small, the topcoded households are not driving\n")
cat("the estimated associations, which is what the proposal expects.\n")

stamp("ALL DONE")
sink(); close(con)
cat("\nFinished. Log in output/sensitivity_s2_s3_log.txt\n")
