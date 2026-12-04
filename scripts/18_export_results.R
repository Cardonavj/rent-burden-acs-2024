# =====================================================================
# Export every predictive result to tidy CSV, so the final document is
# written from files rather than from console scrollback.
#
#   source("scripts/18_export_results.R")
#
# Seconds. Reads the score objects saved by scripts 13 to 16.
# =====================================================================

while (sink.number() > 0) sink()

TAGS <- c(baseline            = "score_baseline",
          pom_income          = "score_pom_with_income",
          tree_income         = "score_tree_with_income",
          nnet_income         = "score_nnet_with_income",
          pom_no_income       = "score_pom_no_income",
          tree_no_income      = "score_tree_no_income",
          nnet_no_income      = "score_nnet_no_income")

scores <- list()
for (nm in names(TAGS)) {
  f <- file.path("output", paste0(TAGS[[nm]], ".rds"))
  if (file.exists(f)) scores[[nm]] <- readRDS(f) else
    cat("MISSING: ", f, "\n", sep = "")
}

# ---- headline metrics ------------------------------------------------
head_tab <- do.call(rbind, lapply(names(scores), function(nm) {
  s <- scores[[nm]]
  data.frame(key = nm, model = s$label,
             accuracy   = s$accuracy,
             off_by_one = s$off_by_one,
             off_by_two = s$off_by_two,
             kappa_unweighted = unname(s$kappa["unweighted"]),
             kappa_linear     = unname(s$kappa["linear"]),
             kappa_quadratic  = unname(s$kappa["quadratic"]))
}))
write.csv(head_tab, file.path("output", "final_predictive_metrics.csv"), row.names = FALSE)
cat("final_predictive_metrics.csv   ", nrow(head_tab), " rows\n", sep = "")

# ---- per-class precision / recall / F1 -------------------------------
pc <- do.call(rbind, lapply(names(scores), function(nm) {
  d <- scores[[nm]]$per_class; d$key <- nm; d$model <- scores[[nm]]$label; d
}))
pc <- pc[, c("key", "model", "category", "precision", "recall", "f1")]
write.csv(pc, file.path("output", "final_perclass_metrics.csv"), row.names = FALSE)
cat("final_perclass_metrics.csv     ", nrow(pc), " rows\n", sep = "")

# ---- confusion matrices, long form -----------------------------------
cm <- do.call(rbind, lapply(names(scores), function(nm) {
  P <- scores[[nm]]$confusion
  expand <- expand.grid(observed = rownames(P), predicted = colnames(P),
                        stringsAsFactors = FALSE)
  expand$share <- as.vector(P)
  expand$key <- nm; expand$model <- scores[[nm]]$label
  expand[, c("key", "model", "observed", "predicted", "share")]
}))
write.csv(cm, file.path("output", "final_confusion_matrices.csv"), row.names = FALSE)
cat("final_confusion_matrices.csv   ", nrow(cm), " rows\n", sep = "")

# ---- network tuning and chosen settings ------------------------------
tun <- list()
for (tag in c("with_income", "no_income")) {
  f <- file.path("output", paste0("nnet_pred_", tag, ".rds"))
  if (!file.exists(f)) next
  o <- readRDS(f)
  d <- o$tuning; d$predictors <- tag
  d$chosen <- (d$size == o$chosen$size) & (d$decay == o$chosen$decay)
  d$nonmonotone_pct <- round(100 * o$nonmonotone, 3)
  tun[[tag]] <- d
}
if (length(tun)) {
  tt <- do.call(rbind, tun)
  write.csv(tt, file.path("output", "final_nnet_tuning.csv"), row.names = FALSE)
  cat("final_nnet_tuning.csv          ", nrow(tt), " rows\n", sep = "")
  print(tt, row.names = FALSE)
}

# ---- tree sizes ------------------------------------------------------
tr <- list()
for (tag in c("with_income", "no_income")) {
  f <- file.path("output", paste0("tree_pred_", tag, ".rds"))
  if (!file.exists(f)) next
  o <- readRDS(f)
  tr[[tag]] <- data.frame(predictors = tag,
    leaves_cut30 = sum(o$tree_30$frame$var == "<leaf>"),
    leaves_cut50 = sum(o$tree_50$frame$var == "<leaf>"))
}
if (length(tr)) {
  tdf <- do.call(rbind, tr)
  write.csv(tdf, file.path("output", "final_tree_sizes.csv"), row.names = FALSE)
  cat("final_tree_sizes.csv           ", nrow(tdf), " rows\n", sep = "")
  print(tdf, row.names = FALSE)
}

cat("\nDone. Five CSVs written to output/.\n")
