# =====================================================================
# Runs Models 2 and 3 and the Phase 6 evaluation, unattended.
#
#   source("scripts/09_run_overnight.R")
#
# Everything is echoed to output/overnight_log.txt as it goes, and each
# model is saved the moment it finishes, so a crash at any point still
# leaves the completed work on disk. Re-running skips anything already saved.
#
# Expect a few hours. Leave the machine awake - Windows sleep suspends the
# process: Settings > System > Power & battery > Screen and sleep >
# "When plugged in, put my device to sleep after" > Never.
# =====================================================================

library(survey)

stopifnot(dir.exists("data/processed"))
dir.create("output", showWarnings = FALSE)

con <- file(file.path("output", "overnight_log.txt"), open = "wt")
sink(con, split = TRUE)

stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

stamp("start")
des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))
stamp("design loaded: ", format(object.size(des), units = "MB"))

f1 <- BURDEN3 ~ LOG_HINCP + EMPLOY
f2 <- update(f1, . ~ . + AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH)
f3 <- update(f2, . ~ . + STRUCTURE + REGION_NAME)

run <- function(f, tag) {
  p <- file.path("output", paste0(tag, ".rds"))
  if (file.exists(p)) { stamp(tag, " already on disk - skipping"); return(readRDS(p)) }
  stamp("fitting ", tag); print(f)
  el <- system.time(m <- svyolr(f, design = des_an))
  stamp(tag, " done in ", round(el["elapsed"]), " s")
  print(summary(m))
  saveRDS(m, p); stamp("saved ", p)
  m
}

m2 <- run(f2, "model2"); gc()
m3 <- run(f3, "model3"); gc()

stamp("evaluation")

cat("\n=== Does the household block add information? ===\n")
print(try(regTermTest(m2, ~ AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH, method = "Wald")))

cat("\n=== Does the housing/geographic block add information? ===\n")
print(try(regTermTest(m3, ~ STRUCTURE + REGION_NAME, method = "Wald")))

cat("\n=== Per-term design-adjusted Wald tests, Model 3 ===\n")
for (v in c("LOG_HINCP","EMPLOY","AGE_BAND","HHTYPE","HH_SIZE",
            "EDUC","RACE_ETH","STRUCTURE","REGION_NAME")) {
  cat("\n--", v, "--\n")
  print(try(regTermTest(m3, as.formula(paste("~", v)), method = "Wald")))
}

cat("\n=== Model 3 odds ratios with 95% CI ===\n")
or <- try(cbind(OR = exp(coef(m3)), exp(confint(m3))))
print(round(or, 4))
try(write.csv(round(or, 5), file.path("output", "model3_odds_ratios.csv")))

stamp("proportional odds check")
rhs <- "LOG_HINCP + EMPLOY + AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH + STRUCTURE + REGION_NAME"
b30 <- svyglm(as.formula(paste("I(as.integer(BURDEN3) >= 2) ~", rhs)),
              design = des_an, family = quasibinomial())
b50 <- svyglm(as.formula(paste("I(as.integer(BURDEN3) >= 3) ~", rhs)),
              design = des_an, family = quasibinomial())
cmp <- data.frame(cut30 = coef(b30), cut50 = coef(b50)[names(coef(b30))])
cmp$diff <- cmp$cut50 - cmp$cut30
print(round(cmp, 4))
write.csv(round(cmp, 5), file.path("output", "proportional_odds_check.csv"))

stamp("ALL DONE")
sink(); close(con)
cat("\nFinished. Full log in output/overnight_log.txt\n")
