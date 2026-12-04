# =====================================================================
# Phase 5/6 - Model 2 of the predictive comparison: an ordinal decision
# tree built by the Frank and Hall (2001) decomposition.
#
#   source("scripts/15_trees_predictive.R")
#
# For an outcome with K ordered categories the method fits K-1 binary
# classifiers, the i-th estimating Pr(Y > category i | X), and recovers
# the three category probabilities by differencing adjacent cumulative
# predictions. For BURDEN3 that is exactly two trees, at the 30 percent
# and 50 percent cutpoints - the same two cutpoints the proportional
# odds model estimates.
#
#   P(not burdened) = 1 - P1
#   P(burdened)     = P1 - P2
#   P(severe)       = P2
#
# where P1 = Pr(GRPIP >= 30) and P2 = Pr(GRPIP >= 50).
#
# Nothing forces P1 >= P2, so the middle probability can come out
# negative. The script counts how often that happens and reports it
# rather than hiding the repair.
#
# Two runs: with household income and without, matching script 14.
# Each tree is grown deep and then pruned by rpart's own 10-fold
# cross-validation. Expect a few minutes per fit.
# =====================================================================

library(rpart)

source(file.path("scripts", "_predictive_metrics.R"))

while (sink.number() > 0) sink()
con <- file(file.path("output", "trees_predictive_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

an <- readRDS(file.path("data", "processed", "predictive_data.rds"))
pred_vars <- c("LOG_HINCP", "EMPLOY", "AGE_GRP", "HHTYPE", "HH_SIZE",
               "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")
an <- an[stats::complete.cases(an[, pred_vars]), ]

lv <- levels(an$BURDEN3)
# the two cumulative targets
an$Y1 <- factor(as.integer(an$BURDEN3) >= 2, levels = c(FALSE, TRUE))  # >= 30%
an$Y2 <- factor(as.integer(an$BURDEN3) >= 3, levels = c(FALSE, TRUE))  # >= 50%

tr <- an[an$SET == "train", ]
te <- an[an$SET == "test",  ]
# mean-1 weights so minsplit/minbucket read in units of records
tr$W <- tr$WGTP / mean(tr$WGTP)
stamp("train ", format(nrow(tr), big.mark = ","),
      "   test ", format(nrow(te), big.mark = ","))

ctrl <- rpart.control(cp = 1e-4, minsplit = 1000, minbucket = 500, xval = 10)

grow_and_prune <- function(target, vars, tag) {
  f <- stats::as.formula(paste(target, "~", paste(vars, collapse = " + ")))
  el <- system.time(
    m <- rpart(f, data = tr, weights = W, method = "class", control = ctrl))
  # prune where cross-validated error is lowest
  cpt <- m$cptable
  best <- cpt[which.min(cpt[, "xerror"]), "CP"]
  m <- prune(m, cp = best)
  cat(sprintf("  %-4s grown in %3.0f s | cp %.2e | %d leaves\n",
              target, el["elapsed"], best, sum(m$frame$var == "<leaf>")))
  m
}

run <- function(vars, label, tag) {
  cat("\n", strrep("-", 66), "\n", label, "\n", sep = "")
  m1 <- grow_and_prune("Y1", vars, tag)
  m2 <- grow_and_prune("Y2", vars, tag)

  p1 <- predict(m1, newdata = te, type = "prob")[, "TRUE"]
  p2 <- predict(m2, newdata = te, type = "prob")[, "TRUE"]

  # Frank and Hall: difference adjacent cumulative predictions
  P <- cbind(1 - p1, p1 - p2, p2)
  colnames(P) <- lv

  neg <- sum(P[, 2] < 0)
  cat("  households with a negative middle probability: ",
      neg, " (", sprintf("%.2f", 100 * neg / nrow(P)), "%)\n", sep = "")
  P[P < 0] <- 0
  P <- P / rowSums(P)          # renormalise after clamping

  ceiling_tab <- data.frame(category = lv,
                            max_prob = round(apply(P, 2, max), 4),
                            ever_predicted = apply(P, 2, max) > 1/3)
  cat("\n  probability ceiling per category\n")
  print(ceiling_tab, row.names = FALSE)

  pred <- factor(lv[max.col(P, ties.method = "first")], levels = lv, ordered = TRUE)
  s <- score_model(te$BURDEN3, pred, te$WGTP, label)
  print_score(s)

  saveRDS(list(tree_30 = m1, tree_50 = m2), file.path("output", paste0("tree_pred_", tag, ".rds")))
  saveRDS(s, file.path("output", paste0("score_tree_", tag, ".rds")))
  invisible(s)
}

s_full  <- run(pred_vars, "ORDINAL TREE with household income", "with_income")
s_noinc <- run(setdiff(pred_vars, "LOG_HINCP"),
               "ORDINAL TREE without household income", "no_income")

# ---- refresh the running comparison ---------------------------------
grab <- function(f) if (file.exists(f)) readRDS(f) else NULL
rows <- Filter(Negate(is.null), list(
  grab(file.path("output", "score_baseline.rds")),
  grab(file.path("output", "score_pom_with_income.rds")),
  grab(file.path("output", "score_pom_no_income.rds")),
  s_full, s_noinc))
cmp <- do.call(rbind, lapply(rows, function(s) data.frame(
  model = s$label,
  accuracy = round(s$accuracy, 4),
  kappa_linear = round(unname(s$kappa["linear"]), 4),
  kappa_quadratic = round(unname(s$kappa["quadratic"]), 4),
  off_by_two = round(s$off_by_two, 4))))
cat("\n\n================ predictive comparison so far ================\n")
print(cmp, row.names = FALSE)
write.csv(cmp, file.path("output", "predictive_comparison.csv"), row.names = FALSE)

stamp("DONE")
sink(); close(con)
cat("\nFinished. Log in output/trees_predictive_log.txt\n")
