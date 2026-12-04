# =====================================================================
# DATA 599 Capstone - R pipeline driver
#
# Open DATA599.Rproj first so the working directory is the project root.
# The Python steps (00-04, 06, 08, 12) must have been run beforehand;
# see README.md.
#
# Total R runtime is roughly five hours, dominated by svyolr() refitting
# the model once per replicate weight. Each long step writes its output to
# disk as it finishes, so a crash does not lose work already completed.
#
# Re-running is NOT automatically safe to do from the top: only step 09
# checks for saved output and skips it. Steps 05b, 07, 10, 11 and 13-18
# repeat
# their work every time. After a failure part-way through, comment out the
# steps that already finished before running this again.
# =====================================================================

stopifnot(dir.exists("data/processed"))
if (!file.exists("data/processed/renters_analysis.csv.gz"))
  stop("Run the Python preparation steps first - see README.md")

t0 <- Sys.time()
step <- function(label, expr) {
  cat("\n", strrep("=", 62), "\n", label, "\n", strrep("=", 62), "\n", sep = "")
  force(expr)
  cat("[elapsed ", round(difftime(Sys.time(), t0, units = "mins")), " min]\n", sep = "")
}

# --- Phase 4: survey design -------------------------------------- ~1 min
step("05b  replicate-weight survey design",
     source("scripts/05b_lean_design.R", echo = TRUE))

# --- syntax check before committing to the long fits -------------- ~30 s
step("07   smoke test (Connecticut only)", {
  STEP <<- "smoke"; source("scripts/07_models.R", echo = TRUE)
})

# --- Phase 5: Model 1 ---------------------------------------------- ~9 min
step("07   Model 1: economic characteristics", {
  STEP <<- "1"; source("scripts/07_models.R", echo = TRUE)
})

# --- Phase 5: Models 2 and 3, Phase 6 tests ----------------------- ~76 min
step("09   Models 2 and 3, Wald tests, proportional odds check",
     source("scripts/09_run_overnight.R", echo = TRUE))

# --- repair stored calls; refit with interpretable age ------------ ~40 min
step("10   Wald test repair and age refit",
     source("scripts/10_fix_and_refit.R", echo = TRUE))

# --- Phase 6: collinearity and sensitivity analysis S1 ------------ ~42 min
step("11   collinearity diagnostics and sensitivity analysis S1",
     source("scripts/11_sensitivity_s1.R", echo = TRUE))

# --- Phase 4: partition for the predictive arm --------------------- ~1 min
step("13   stratified 70/30 partition, seed 599",
     source("scripts/13_partition.R", echo = TRUE))

# --- Phase 5: predictive Model 1 (POM) ----------------------------- ~4 min
step("14   proportional odds model on the training partition",
     source("scripts/14_pom_predictive.R", echo = TRUE))

step("14b  probability ceiling diagnostic",
     source("scripts/14b_pom_probability_diagnostic.R", echo = TRUE))

# --- Phase 5: predictive Model 2 (Frank & Hall trees) -------------- ~6 min
step("15   ordinal decision trees",
     source("scripts/15_trees_predictive.R", echo = TRUE))

# --- Phase 5: predictive Model 3 (Cheng network) ------------------ ~35 min
step("16   ordinal neural network, 3-fold CV over the tuning grid",
     source("scripts/16_nnet_predictive.R", echo = TRUE))

# --- Phase 6: sensitivity analyses S2 and S3 ---------------------- ~55 min
step("17   S3 (zero income) then S2 (topcode refit)",
     source("scripts/17_sensitivity_s2_s3.R", echo = TRUE))

# --- Phase 6: export the result tables ----------------------------- ~1 min
step("18   export tidy result CSVs",
     source("scripts/18_export_results.R", echo = TRUE))

# --- Phase 6: design-based intervals for the predictive metrics ---- ~2 min
step("22   replicate-weight intervals for the predictive comparison",
     source("scripts/22_predictive_intervals.R", echo = TRUE))

# --- Phase 7: dashboard estimates ---------------------------------- ~3 min
step("20   dashboard estimates with design-based standard errors",
     source("scripts/20_dashboard_data.R", echo = TRUE))

cat("\nPipeline complete in",
    round(difftime(Sys.time(), t0, units = "mins")), "minutes.\n")
cat("Now run: python3 scripts/12_forest_plot.py\n")
cat("    then: python3 scripts/19_predictive_figures.py\n")
cat("    then: python3 scripts/21_build_dashboard.py\n")
