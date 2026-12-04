# =====================================================================
# Shared scoring functions for the predictive arm (Phase 6).
#
#   source("scripts/_predictive_metrics.R")
#
# Every metric is weighted by WGTP, so it describes the population of
# renter households rather than the unweighted sample. No design-based
# uncertainty is claimed here: the replicate weights are for the
# inferential arm only, as the proposal states.
# =====================================================================

# Weighted confusion matrix as PROPORTIONS of total weight.
# Rows are observed, columns predicted, both in category order.
wconfusion <- function(observed, predicted, w, levels_ = levels(observed)) {
  stopifnot(length(observed) == length(predicted), length(observed) == length(w))
  o <- factor(as.character(observed), levels = levels_)
  p <- factor(as.character(predicted), levels = levels_)
  keep <- !is.na(o) & !is.na(p) & !is.na(w)
  tab <- tapply(w[keep], list(o[keep], p[keep]), sum)
  tab[is.na(tab)] <- 0
  tab <- matrix(as.numeric(tab), nrow = length(levels_),
                dimnames = list(observed = levels_, predicted = levels_))
  tab / sum(tab)
}

# Agreement weights. "unweighted" = 1 on the diagonal and 0 elsewhere,
# which recovers ordinary kappa. Linear and quadratic are the two schemes
# the proposal reports (Cohen, 1968).
agreement_weights <- function(n, scheme = c("linear", "quadratic", "unweighted")) {
  scheme <- match.arg(scheme)
  d <- abs(outer(seq_len(n), seq_len(n), "-"))
  switch(scheme,
         unweighted = (d == 0) * 1,
         linear     = 1 - d / (n - 1),
         quadratic  = 1 - (d / (n - 1))^2)
}

# Weighted kappa:  (p_w - p_e) / (1 - p_e)
wkappa <- function(P, scheme = "linear") {
  n <- nrow(P)
  W <- agreement_weights(n, scheme)
  rows <- rowSums(P); cols <- colSums(P)
  p_w <- sum(W * P)
  p_e <- sum(W * outer(rows, cols))
  if (isTRUE(all.equal(p_e, 1))) return(NA_real_)   # undefined
  (p_w - p_e) / (1 - p_e)
}

# Precision, recall and F1 one category against the rest.
one_vs_rest <- function(P) {
  lv <- rownames(P)
  do.call(rbind, lapply(seq_along(lv), function(c_) {
    tp <- P[c_, c_]
    fp <- sum(P[-c_, c_])
    fn <- sum(P[c_, -c_])
    prec <- if (tp + fp > 0) tp / (tp + fp) else NA_real_
    rec  <- if (tp + fn > 0) tp / (tp + fn) else NA_real_
    f1   <- if (!is.na(prec) && !is.na(rec) && prec + rec > 0)
              2 * prec * rec / (prec + rec) else NA_real_
    data.frame(category = lv[c_], precision = prec, recall = rec, f1 = f1)
  }))
}

# Everything a model reports, in one place.
score_model <- function(observed, predicted, w, label) {
  P <- wconfusion(observed, predicted, w)
  list(
    label      = label,
    confusion  = P,
    accuracy   = sum(diag(P)),
    off_by_one = sum(P[abs(row(P) - col(P)) == 1]),
    off_by_two = sum(P[abs(row(P) - col(P)) == 2]),
    kappa      = c(unweighted = wkappa(P, "unweighted"),
                   linear     = wkappa(P, "linear"),
                   quadratic  = wkappa(P, "quadratic")),
    per_class  = one_vs_rest(P))
}

print_score <- function(s) {
  cat("\n================ ", s$label, " ================\n", sep = "")
  cat("\nWeighted confusion matrix (share of all renter households)\n")
  print(round(s$confusion, 4))
  cat(sprintf("\naccuracy            %.4f\n", s$accuracy))
  cat(sprintf("off by one category %.4f\n", s$off_by_one))
  cat(sprintf("off by two          %.4f\n", s$off_by_two))
  cat("\nkappa\n"); print(round(s$kappa, 4))
  cat("\nprecision / recall / F1, one category against the rest\n")
  print(round_df(s$per_class))
  invisible(s)
}

round_df <- function(d, k = 4) {
  num <- vapply(d, is.numeric, logical(1))
  d[num] <- lapply(d[num], round, k)
  d
}
