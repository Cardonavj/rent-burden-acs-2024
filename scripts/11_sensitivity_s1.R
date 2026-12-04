# =====================================================================
# Phase 6 - collinearity diagnostics (instant) and Sensitivity Analysis
# S1: alternative burden thresholds at 25/45 instead of 30/50.
#
#   source("scripts/11_sensitivity_s1.R")
#
# The collinearity table prints within seconds. The S1 refit is another
# svyolr fit, roughly 40 minutes. Leave it running.
# =====================================================================

library(survey)

con <- file(file.path("output","sensitivity_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

# ---- collinearity: how do estimates move as blocks are added? --------
stamp("collinearity diagnostics")
m1 <- readRDS(file.path("output","model1.rds"))
m2 <- readRDS(file.path("output","model2.rds"))
m3 <- readRDS(file.path("output","model3_agegrp.rds"))

grab <- function(m, nm) {
  b <- coef(m); s <- sqrt(diag(vcov(m)))
  c(coef = unname(b[nm]), se = unname(s[nm]))
}
shared <- c("LOG_HINCP","EMPLOYNot in labor force","EMPLOYUnemployed")
tab <- do.call(rbind, lapply(shared, function(nm)
  data.frame(term = nm,
             b1 = grab(m1,nm)[1], se1 = grab(m1,nm)[2],
             b2 = grab(m2,nm)[1], se2 = grab(m2,nm)[2],
             b3 = grab(m3,nm)[1], se3 = grab(m3,nm)[2])))
cat("\n=== Coefficients and SEs for terms common to all three models ===\n")
print(round(tab[,-1], 5), row.names = FALSE)
cat("\nterms:", paste(tab$term, collapse = " | "), "\n")
cat("\nSE inflation, Model 1 -> Model 3:\n")
print(round(tab$se3 / tab$se1, 3))
write.csv(tab, file.path("output","collinearity_table.csv"), row.names = FALSE)

# correlation among the continuous / ordinal predictors
des <- readRDS(file.path("data","processed","renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))
v <- des_an$variables
num <- data.frame(
  log_income = v$LOG_HINCP,
  hh_size    = v$HH_SIZE,
  age        = as.integer(factor(v$AGE_BAND)),
  educ       = as.integer(factor(v$EDUC, levels = c("Less than high school",
                "High school / GED","Some college / associate",
                "Bachelor's degree","Graduate / professional"))))
cat("\n=== Pearson correlations among continuous/ordinal predictors ===\n")
print(round(cor(num, use = "complete.obs"), 3))

# ---- S1: alternative thresholds --------------------------------------
stamp("S1: refitting with burden categories at 25 / 45")
des_s1 <- update(des_an,
  BURDEN3_ALT = factor(
    cut(GRPIP, c(-0.1, 24.9, 44.9, 999),
        labels = c("Not burdened (<25%)","Burdened (25-44%)","Severely burdened (>=45%)")),
    levels = c("Not burdened (<25%)","Burdened (25-44%)","Severely burdened (>=45%)"),
    ordered = TRUE),
  AGE_GRP = relevel(factor(as.character(AGE_BAND)), ref = "25-34"))

cat("\n=== Distribution under the alternative thresholds ===\n")
print(svymean(~BURDEN3_ALT, subset(des_s1, !is.na(BURDEN3_ALT))))

f_s1 <- BURDEN3_ALT ~ LOG_HINCP + EMPLOY + AGE_GRP + HHTYPE + HH_SIZE +
                      EDUC + RACE_ETH + STRUCTURE + REGION_NAME
el <- system.time(ms1 <- svyolr(f_s1, design = subset(des_s1, !is.na(BURDEN3_ALT))))
stamp("S1 done in ", round(el["elapsed"]), " s")
ms1$call$formula <- f_s1
print(summary(ms1))
saveRDS(ms1, file.path("output","model_s1_alt_thresholds.rds"))

# side-by-side with the primary model
k  <- length(coef(ms1))
or1 <- exp(coef(m3)); or2 <- exp(coef(ms1))
common <- intersect(names(or1), names(or2))
cmp <- data.frame(primary_30_50 = round(or1[common], 4),
                  alt_25_45     = round(or2[common], 4))
cmp$pct_change <- round(100 * (cmp$alt_25_45 - cmp$primary_30_50) / cmp$primary_30_50, 1)
cat("\n=== Odds ratios: primary (30/50) vs alternative (25/45) ===\n")
print(cmp)
write.csv(cmp, file.path("output","s1_threshold_comparison.csv"))

stamp("ALL DONE")
sink(); close(con)
cat("\nFinished. Log in output/sensitivity_log.txt\n")
