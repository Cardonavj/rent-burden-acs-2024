# =====================================================================
# Two fixes to last night's run.
#
# (1) regTermTest failed with "object 'f' not found". svyolr stored the
#     CALL, in which the formula is the symbol `f` - a local variable in
#     the fitting function that no longer exists. Substituting the real
#     formula object into the stored call repairs it. No refit needed.
#
# (2) AGE_BAND was declared an ORDERED factor, so R applied orthogonal
#     polynomial contrasts (.L, .Q, .C, ^4, ^5). Those are not
#     interpretable in a write-up, and they hide the U-shape that is the
#     most interesting descriptive finding. Refitting Model 3 with age as
#     an unordered factor referenced to 25-34 (the least-burdened band)
#     gives one odds ratio per age group. ~40 minutes.
#
#   source("scripts/10_fix_and_refit.R")
# =====================================================================

library(survey)

con <- file(file.path("output", "fix_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))

f1 <- BURDEN3 ~ LOG_HINCP + EMPLOY
f2 <- update(f1, . ~ . + AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH)
f3 <- update(f2, . ~ . + STRUCTURE + REGION_NAME)

# ---- (1) repair the stored calls, then run the Wald tests ------------
m2 <- readRDS(file.path("output","model2.rds")); m2$call$formula <- f2
m3 <- readRDS(file.path("output","model3.rds")); m3$call$formula <- f3

stamp("Wald tests")
cat("\n=== Household block (Model 2 vs Model 1 terms) ===\n")
print(regTermTest(m2, ~ AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH, method = "Wald"))
cat("\n=== Housing/geographic block (Model 3 vs Model 2 terms) ===\n")
print(regTermTest(m3, ~ STRUCTURE + REGION_NAME, method = "Wald"))

cat("\n=== Per-term Wald tests, Model 3 ===\n")
for (v in c("LOG_HINCP","EMPLOY","AGE_BAND","HHTYPE","HH_SIZE",
            "EDUC","RACE_ETH","STRUCTURE","REGION_NAME")) {
  cat("\n--", v, "--\n"); print(regTermTest(m3, as.formula(paste("~", v)), method = "Wald"))
}
saveRDS(m2, file.path("output","model2.rds"))
saveRDS(m3, file.path("output","model3.rds"))
stamp("Wald tests done, repaired models re-saved")

# ---- (2) refit Model 3 with an interpretable age variable ------------
stamp("refitting Model 3 with unordered AGE_BAND (reference: 25-34)")
des_an <- update(des_an,
  AGE_GRP = relevel(factor(as.character(AGE_BAND)), ref = "25-34"))

f3b <- BURDEN3 ~ LOG_HINCP + EMPLOY + AGE_GRP + HHTYPE + HH_SIZE +
                 EDUC + RACE_ETH + STRUCTURE + REGION_NAME
el <- system.time(m3b <- svyolr(f3b, design = des_an))
stamp("done in ", round(el["elapsed"]), " s")
m3b$call$formula <- f3b
print(summary(m3b))
saveRDS(m3b, file.path("output","model3_agegrp.rds"))

cat("\n=== Odds ratios, Model 3 (interpretable age), coefficients only ===\n")
k  <- length(coef(m3b))
or <- cbind(OR = exp(coef(m3b)), exp(confint(m3b))[seq_len(k), , drop = FALSE])
print(round(or, 4))
write.csv(round(or, 5), file.path("output","model3_odds_ratios.csv"))

cat("\n=== Wald test for age ===\n")
print(regTermTest(m3b, ~ AGE_GRP, method = "Wald"))

stamp("ALL DONE")
sink(); close(con)
cat("\nFinished. Log in output/fix_log.txt\n")
