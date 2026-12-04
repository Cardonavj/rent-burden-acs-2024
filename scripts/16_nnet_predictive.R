# =====================================================================
# Phase 5/6 - Model 3 of the predictive comparison: an ordinal neural
# network, built as Cheng (2007) describes.
#
#   source("scripts/16_nnet_predictive.R")
#
# A household in category k of K is given a CUMULATIVE target rather
# than a one-hot one: the first k entries are 1 and the rest 0, so
#   not burdened      -> (1, 0, 0)
#   cost burdened     -> (1, 1, 0)
#   severely burdened -> (1, 1, 1)
# The output layer carries one sigmoid unit per category and is NOT
# normalised across units (softmax = FALSE), so each unit estimates
# whether the household stands at or above its own category. nnet with
# softmax = FALSE and entropy = FALSE trains those units on squared
# error, which is what Cheng's experiments use.
#
# The predicted category is the LAST output unit above 0.5, scanning in
# order. Nothing forces the outputs to decrease across categories, so
# the script also counts non-monotone output patterns - a figure the
# proposal commits to reporting.
#
# THIS IS THE SLOW SCRIPT. Tuning fits 4 configurations across 3 folds,
# then refits the winner, for each of the two predictor sets. It prints
# an estimated total after the first fold so you can judge whether to
# leave it running.
# =====================================================================

library(nnet)

source(file.path("scripts", "_predictive_metrics.R"))

while (sink.number() > 0) sink()
con <- file(file.path("output", "nnet_predictive_log.txt"), open = "wt"); sink(con, split = TRUE)
stamp <- function(...) cat(format(Sys.time(), "[%H:%M:%S] "), ..., "\n", sep = "")

set.seed(599)

an <- readRDS(file.path("data", "processed", "predictive_data.rds"))
pred_vars <- c("LOG_HINCP", "EMPLOY", "AGE_GRP", "HHTYPE", "HH_SIZE",
               "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")
an <- an[stats::complete.cases(an[, pred_vars]), ]
lv <- levels(an$BURDEN3)
K  <- length(lv)

# cumulative targets: row k has 1s in the first k positions
Y <- matrix(0, nrow(an), K, dimnames = list(NULL, lv))
for (k in seq_len(K)) Y[, k] <- as.integer(as.integer(an$BURDEN3) >= k)

build_X <- function(vars) {
  # one model matrix over ALL rows, so train and test share columns
  X <- stats::model.matrix(stats::as.formula(paste("~", paste(vars, collapse = " + "))),
                           data = an)[, -1, drop = FALSE]
  # standardise the continuous inputs on TRAINING statistics only
  cont <- intersect(c("LOG_HINCP", "HH_SIZE"), colnames(X))
  itr  <- which(an$SET == "train")
  for (v in cont) {
    mu <- mean(X[itr, v]); sdv <- stats::sd(X[itr, v])
    X[, v] <- (X[, v] - mu) / sdv
  }
  X
}

predict_category <- function(o) {
  apply(o, 1, function(r) { k <- which(r > 0.5); if (length(k)) max(k) else 1L })
}

GRID <- data.frame(size  = c(4, 8, 16, 8),
                   decay = c(1e-3, 1e-3, 1e-3, 1e-1))

run <- function(vars, label, tag) {
  cat("\n", strrep("=", 66), "\n", label, "\n", strrep("=", 66), "\n", sep = "")
  X <- build_X(vars)
  itr <- which(an$SET == "train"); ite <- which(an$SET == "test")
  Xtr <- X[itr, , drop = FALSE]; Ytr <- Y[itr, , drop = FALSE]
  Xte <- X[ite, , drop = FALSE]
  wtr <- an$WGTP[itr] / mean(an$WGTP[itr])
  ytr_cat <- an$BURDEN3[itr]
  cat("inputs: ", ncol(X), " columns\n", sep = "")

  # ---- 3-fold cross-validation within the training partition --------
  fold <- integer(length(itr))
  for (l in lv) {                      # stratified folds
    i <- which(ytr_cat == l)
    fold[i] <- sample(rep_len(1:3, length(i)))
  }

  first <- TRUE
  cv <- do.call(rbind, lapply(seq_len(nrow(GRID)), function(g) {
    sz <- GRID$size[g]; dc <- GRID$decay[g]
    ks <- sapply(1:3, function(f) {
      tr_i <- which(fold != f); va_i <- which(fold == f)
      el <- system.time(
        m <- nnet(x = Xtr[tr_i, , drop = FALSE], y = Ytr[tr_i, , drop = FALSE],
                  weights = wtr[tr_i], size = sz, decay = dc,
                  softmax = FALSE, entropy = FALSE, linout = FALSE,
                  maxit = 200, MaxNWts = 20000, trace = FALSE))
      if (first) {
        cat(sprintf("  first fold fit took %.0f s -> tuning this model ~%.0f min\n",
                    el["elapsed"], el["elapsed"] * nrow(GRID) * 3 / 60))
        first <<- FALSE
      }
      o <- predict(m, newdata = Xtr[va_i, , drop = FALSE])
      p <- factor(lv[predict_category(o)], levels = lv, ordered = TRUE)
      wkappa(wconfusion(ytr_cat[va_i], p, wtr[va_i], lv), "linear")
    })
    data.frame(size = sz, decay = dc, kappa = mean(ks))
  }))
  cat("\ncross-validated linear kappa within the training partition\n")
  print(round_df(cv), row.names = FALSE)

  best <- cv[which.max(cv$kappa), ]
  cat(sprintf("\nchosen: size %d, decay %g\n", best$size, best$decay))

  # ---- refit the winner on the whole training partition -------------
  el <- system.time(
    m <- nnet(x = Xtr, y = Ytr, weights = wtr, size = best$size, decay = best$decay,
              softmax = FALSE, entropy = FALSE, linout = FALSE,
              maxit = 300, MaxNWts = 20000, trace = FALSE))
  stamp("refit in ", round(el["elapsed"]), " s")

  o <- predict(m, newdata = Xte)
  nonmono <- mean(apply(o, 1, function(r) any(diff(r) > 1e-8)))
  cat(sprintf("non-monotone output patterns on the test set: %.2f%%\n", 100 * nonmono))
  cat("(output unit 1 is 1 for every household by construction, so it carries no information)\n")

  pred <- factor(lv[predict_category(o)], levels = lv, ordered = TRUE)
  s <- score_model(an$BURDEN3[ite], pred, an$WGTP[ite], label)
  print_score(s)

  saveRDS(list(model = m, tuning = cv, chosen = best, nonmonotone = nonmono),
          file.path("output", paste0("nnet_pred_", tag, ".rds")))
  saveRDS(s, file.path("output", paste0("score_nnet_", tag, ".rds")))
  invisible(s)
}

s_full  <- run(pred_vars, "ORDINAL NEURAL NETWORK with household income", "with_income")
s_noinc <- run(setdiff(pred_vars, "LOG_HINCP"),
               "ORDINAL NEURAL NETWORK without household income", "no_income")

# ---- the full comparison --------------------------------------------
grab <- function(f) if (file.exists(f)) readRDS(f) else NULL
rows <- Filter(Negate(is.null), list(
  grab(file.path("output", "score_baseline.rds")),
  grab(file.path("output", "score_pom_with_income.rds")),
  grab(file.path("output", "score_tree_with_income.rds")),
  grab(file.path("output", "score_nnet_with_income.rds")),
  grab(file.path("output", "score_pom_no_income.rds")),
  grab(file.path("output", "score_tree_no_income.rds")),
  grab(file.path("output", "score_nnet_no_income.rds"))))
cmp <- do.call(rbind, lapply(rows, function(s) data.frame(
  model = s$label,
  accuracy = round(s$accuracy, 4),
  kappa_linear = round(unname(s$kappa["linear"]), 4),
  kappa_quadratic = round(unname(s$kappa["quadratic"]), 4),
  off_by_two = round(s$off_by_two, 4))))
cat("\n\n================ all three models ================\n")
print(cmp, row.names = FALSE)
write.csv(cmp, file.path("output", "predictive_comparison.csv"), row.names = FALSE)

stamp("DONE")
sink(); close(con)
cat("\nFinished. Log in output/nnet_predictive_log.txt\n")
