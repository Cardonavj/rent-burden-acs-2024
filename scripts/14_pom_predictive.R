# =====================================================================
# Phase 5/6 - Model 1 of the predictive comparison: the proportional
# odds model, refit on the TRAINING partition only and scored on the
# held-out test households.
#
#   source("scripts/14_pom_predictive.R")
#
# This is NOT the inferential model. That one stays fitted on the full
# sample under the replicate-weight design (output/model3_agegrp.rds)
# and is where the odds ratios and design-based intervals come from.
# Here the same specification is refit with MASS::polr using WGTP as
# case weights, because a performance claim has to be made on cases the
# model has not seen.
#
# Two fits: with household income and without. Income is the
# denominator of the outcome, so a model given it predicts well partly
# by construction; reporting both shows what the other characteristics
# carry on their own.
#
# Expect a few minutes per fit.
# =====================================================================

library(MASS)

source(file.path("scripts", "_predictive_metrics.R"))

while (sink.number() > 0) sink()
con <- file(file.path("output", "pom_predictive_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

an <- readRDS(file.path("data", "processed", "predictive_data.rds"))
stamp("loaded ", format(nrow(an), big.mark = ","), " records")

pred_vars <- c("LOG_HINCP", "EMPLOY", "AGE_GRP", "HHTYPE", "HH_SIZE",
               "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")

# ---- guard: no missing or infinite predictor values -----------------
bad <- sapply(an[, pred_vars], function(x)
         sum(is.na(x) | (is.numeric(x) & !is.finite(as.numeric(x)))))
if (any(bad > 0)) {
  cat("\nrows with missing/infinite values per predictor:\n"); print(bad[bad > 0])
  keep <- stats::complete.cases(an[, pred_vars]) &
          is.finite(an$LOG_HINCP) & is.finite(an$HH_SIZE)
  cat("dropping ", sum(!keep), " of ", nrow(an), " records\n", sep = "")
  an <- an[keep, ]
} else cat("\nno missing or infinite predictor values\n")

tr <- an[an$SET == "train", ]
te <- an[an$SET == "test",  ]
stamp("train ", format(nrow(tr), big.mark = ","),
      "   test ", format(nrow(te), big.mark = ","))

# Scaling the weights by a constant multiplies the log-likelihood by
# that constant and leaves the maximum where it was, so the coefficients
# are unchanged. It only keeps the optimiser's numbers in a sane range.
tr$W <- tr$WGTP / mean(tr$WGTP)

fit_and_score <- function(vars, label, tag) {
  f <- stats::as.formula(paste("BURDEN3 ~", paste(vars, collapse = " + ")))
  cat("\n", strrep("-", 62), "\n", label, "\n  ", deparse(f), "\n", sep = "")
  el <- system.time(
    m <- polr(f, data = tr, weights = W, method = "logistic", Hess = TRUE))
  stamp("fitted in ", round(el["elapsed"]), " s")

  pred <- predict(m, newdata = te, type = "class")
  s <- score_model(te$BURDEN3, pred, te$WGTP, label)
  print_score(s)

  saveRDS(m, file.path("output", paste0("pom_pred_", tag, ".rds")))
  saveRDS(s, file.path("output", paste0("score_pom_", tag, ".rds")))

  # the odds ratios, for comparison with the inferential model later
  or <- data.frame(term = names(coef(m)), odds_ratio = round(exp(coef(m)), 4))
  write.csv(or, file.path("output", paste0("pom_pred_", tag, "_or.csv")),
            row.names = FALSE)
  invisible(s)
}

s_full <- fit_and_score(pred_vars, "POM with household income", "with_income")
s_noinc <- fit_and_score(setdiff(pred_vars, "LOG_HINCP"),
                         "POM without household income", "no_income")

# ---- side by side against the baseline ------------------------------
baseline <- readRDS(file.path("output", "score_baseline.rds"))
cmp <- data.frame(
  model    = c(baseline$label, s_full$label, s_noinc$label),
  accuracy = round(c(baseline$accuracy, s_full$accuracy, s_noinc$accuracy), 4),
  kappa_linear    = round(c(baseline$kappa["linear"],
                            s_full$kappa["linear"], s_noinc$kappa["linear"]), 4),
  kappa_quadratic = round(c(baseline$kappa["quadratic"],
                            s_full$kappa["quadratic"], s_noinc$kappa["quadratic"]), 4),
  off_by_two      = round(c(baseline$off_by_two,
                            s_full$off_by_two, s_noinc$off_by_two), 4))
cat("\n\n================ where the POM stands ================\n")
print(cmp, row.names = FALSE)
write.csv(cmp, file.path("output", "predictive_comparison.csv"), row.names = FALSE)

stamp("DONE")
sink(); close(con)
cat("\nFinished. Log in output/pom_predictive_log.txt\n")
