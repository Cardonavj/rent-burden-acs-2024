# =====================================================================
# Phases 5-6 - Nested ordinal models of housing cost burden
#
# Run ONE model per R session:
#     Rscript scripts/07_models.R smoke
#     Rscript scripts/07_models.R 1
#     Rscript scripts/07_models.R 2
#     Rscript scripts/07_models.R 3
#     Rscript scripts/07_models.R eval
#
# Running each in a fresh session keeps peak memory down: svyolr() refits
# the model once per replicate weight (81 fits over ~330,000 records), and
# holding several fitted objects at once is what exhausts memory.
#
# PREFER Rscript FROM A TERMINAL over RStudio for the real fits - RStudio
# keeps extra copies of objects for its Environment pane.
# =====================================================================

library(survey)

# Choose the step either way:
#   RStudio  ->  STEP <- "1"; source("scripts/07_models.R", echo = TRUE)
#   terminal ->  Rscript scripts/07_models.R 1
args <- commandArgs(trailingOnly = TRUE)
step <- if (length(args)) args[1] else if (exists("STEP")) STEP else "smoke"
cat("STEP =", step, "\n")

stopifnot(dir.exists("data/processed"))
des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))
dir.create("output", showWarnings = FALSE)

cat("design loaded:", format(object.size(des), units = "MB"), "\n")

f1 <- BURDEN3 ~ LOG_HINCP + EMPLOY
f2 <- update(f1, . ~ . + AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH)
f3 <- update(f2, . ~ . + STRUCTURE + REGION_NAME)

fit <- function(f, tag) {
  cat("\n=== fitting", tag, "===\n"); print(f)
  el <- system.time(m <- svyolr(f, design = des_an))
  cat("elapsed:", round(el["elapsed"]), "seconds\n")
  print(summary(m))
  saveRDS(m, file.path("output", paste0(tag, ".rds")))
  cat("saved output/", tag, ".rds\n", sep = "")
  invisible(m)
}

if (step == "smoke") {
  # SMOKE TEST: one state, full replicate structure left intact.
  # (An earlier version sliced the replicate matrix directly, which can
  # corrupt the design object - do not do that.)
  cat("=== SMOKE TEST: Connecticut only, full 80 replicates ===\n")
  d <- subset(des_an, STATE == "09")
  cat("records:", nrow(d$variables), "\n")
  m <- svyolr(BURDEN3 ~ LOG_HINCP + EMPLOY, design = d)
  print(summary(m))
  cat("\nSmoke test OK. Now run:  Rscript scripts/07_models.R 1\n")

} else if (step == "1") { fit(f1, "model1")
} else if (step == "2") { fit(f2, "model2")
} else if (step == "3") { fit(f3, "model3")

} else if (step == "eval") {
  m2 <- readRDS(file.path("output", "model2.rds"))
  m3 <- readRDS(file.path("output", "model3.rds"))

  cat("\n=== Does the household block add information? ===\n")
  print(regTermTest(m2, ~ AGE_BAND + HHTYPE + HH_SIZE + EDUC + RACE_ETH,
                    method = "Wald"))
  cat("\n=== Does the housing/geographic block add information? ===\n")
  print(regTermTest(m3, ~ STRUCTURE + REGION_NAME, method = "Wald"))

  cat("\n=== Per-term design-adjusted Wald tests, Model 3 ===\n")
  for (v in c("LOG_HINCP","EMPLOY","AGE_BAND","HHTYPE","HH_SIZE",
              "EDUC","RACE_ETH","STRUCTURE","REGION_NAME")) {
    cat("\n--", v, "--\n")
    print(regTermTest(m3, as.formula(paste("~", v)), method = "Wald"))
  }

  or <- cbind(OR = exp(coef(m3)), exp(confint(m3)))
  print(round(or, 3))
  write.csv(round(or, 4), file.path("output", "model3_odds_ratios.csv"))

} else stop("unknown step: ", step)

cat("\n"); print(sessionInfo()$R.version$version.string)
