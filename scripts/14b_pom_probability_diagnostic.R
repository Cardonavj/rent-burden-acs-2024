# =====================================================================
# Phase 6 diagnostic - why the proportional odds model never predicts
# the middle burden category.
#
#   source("scripts/14b_pom_probability_diagnostic.R")
#
# Runs in seconds. Reads the two fits saved by 14_pom_predictive.R.
#
# A category is predicted only when it is the most probable of the
# three. Because the three probabilities sum to 1, the winner must
# exceed 1/3. This script reports, for each category, how high its
# predicted probability ever gets - so "never predicted" can be shown
# to be structural rather than a near miss.
# =====================================================================

library(MASS)

while (sink.number() > 0) sink()
con <- file(file.path("output", "pom_probability_diagnostic.txt"), open = "wt")
sink(con, split = TRUE)

an <- readRDS(file.path("data", "processed", "predictive_data.rds"))
pred_vars <- c("LOG_HINCP", "EMPLOY", "AGE_GRP", "HHTYPE", "HH_SIZE",
               "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")
an <- an[stats::complete.cases(an[, pred_vars]), ]
te <- an[an$SET == "test", ]

THRESHOLD <- 1/3   # a category cannot be the argmax below this

report <- function(tag, label) {
  m <- readRDS(file.path("output", paste0("pom_pred_", tag, ".rds")))
  p <- predict(m, newdata = te, type = "probs")
  cat("\n", strrep("=", 66), "\n", label, "\n", strrep("=", 66), "\n", sep = "")

  tab <- do.call(rbind, lapply(seq_len(ncol(p)), function(j) {
    data.frame(
      category   = colnames(p)[j],
      min        = round(min(p[, j]), 4),
      median     = round(stats::median(p[, j]), 4),
      max        = round(max(p[, j]), 4),
      pct_over_1_3 = round(100 * mean(p[, j] > THRESHOLD), 2),
      ever_predicted = max(p[, j]) > THRESHOLD)
  }))
  print(tab, row.names = FALSE)

  dead <- tab$category[!tab$ever_predicted]
  if (length(dead)) {
    cat("\nNever predicted for any household: ", paste(dead, collapse = "; "), "\n", sep = "")
    cat("Its probability peaks at ",
        sprintf("%.4f", max(tab$max[!tab$ever_predicted])),
        ", below the ", sprintf("%.4f", THRESHOLD),
        " a category must exceed to be the most likely of three.\n", sep = "")
    cat("This is structural, not a threshold effect.\n")
  } else {
    cat("\nEvery category is predicted for at least some households.\n")
  }
  invisible(tab)
}

t1 <- report("with_income", "POM WITH household income")
t2 <- report("no_income",   "POM WITHOUT household income")

write.csv(cbind(model = "with_income", t1),
          file.path("output", "pom_prob_ceiling_with_income.csv"), row.names = FALSE)
write.csv(cbind(model = "no_income", t2),
          file.path("output", "pom_prob_ceiling_no_income.csv"), row.names = FALSE)

sink(); close(con)
cat("\nFinished. Log in output/pom_probability_diagnostic.txt\n")
