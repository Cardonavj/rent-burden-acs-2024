# =====================================================================
# Phase 6 (addition) - design-based standard errors for the predictive
# metrics.
#
#   source("scripts/22_predictive_intervals.R")
#
# Table 5.12 reports accuracy and weighted kappa as point estimates on a
# single test partition, with no uncertainty attached. This script
# supplies it, using the same replicate structure as the rest of the
# project rather than a bootstrap: each metric is recomputed once per
# replicate weight over the test domain, and the Successive Difference
# Replication formula gives the variance.
#
#   V(theta) = (4/80) * sum_r (theta_r - theta)^2
#
# No model is refitted. The fitted objects are reloaded and re-predicted,
# which takes seconds.
#
# The script VERIFIES ITSELF: every point estimate it recomputes must
# match output/final_predictive_metrics.csv before any standard error is
# reported. A mismatch means the prediction path has drifted, and the
# script stops rather than publishing a number that disagrees with the
# document.
#
# Writes: output/final_predictive_intervals.csv
#         output/final_predictive_differences.csv
#         output/predictive_intervals_log.txt
# =====================================================================

while (sink.number() > 0) sink()

library(readr)
library(MASS)
library(rpart)
library(nnet)

stopifnot(dir.exists("output"), dir.exists(file.path("data", "processed")))
source(file.path("scripts", "_predictive_metrics.R"))

con <- file(file.path("output", "predictive_intervals_log.txt"), open = "wt")
sink(con, split = TRUE)
t0 <- Sys.time()
stamp <- function(...) cat("[", format(Sys.time(), "%H:%M:%S"), "] ", ..., "\n", sep = "")

SCALE <- 4 / 80            # SDR, matching svrepdesign(type="JK1", scale=4/80)
RW    <- paste0("WGTP", 1:80)
DF    <- 79                # design degrees of freedom
TCRIT <- qt(0.975, DF)

an <- readRDS(file.path("data", "processed", "predictive_data.rds"))
lv <- levels(an$BURDEN3)
stopifnot(length(lv) == 3)

# Script 13 subset a larger frame, so `an` carries inherited, non-sequential
# rownames. Carry an explicit index instead of trusting rownames to align
# with the replicate-weight matrix.
an$.row <- seq_len(nrow(an))

# ---- rejoin the replicate weights by SERIALNO -----------------------
stamp("reading replicate weights")
rw <- read_csv(file.path("data", "processed", "renters_analysis.csv.gz"),
               col_select = tidyselect::all_of(c("SERIALNO", RW)),
               col_types = cols(SERIALNO = col_character(), .default = col_double()))
rw <- as.data.frame(rw)

an$SERIALNO <- as.character(an$SERIALNO)
idx <- match(an$SERIALNO, rw$SERIALNO)
if (anyNA(idx)) stop(sum(is.na(idx)), " records could not be matched to replicate weights")
RWM <- as.matrix(rw[idx, RW])        # rows aligned to `an`
stopifnot(nrow(RWM) == nrow(an), ncol(RWM) == 80)
cat("replicate weights joined for", format(nrow(RWM), big.mark = ","), "records\n")
rm(rw); invisible(gc())

# ---- the three metrics, as one function of (truth, pred, w) ---------
metrics <- function(obs, pred, w) {
  P <- wconfusion(obs, pred, w)
  c(accuracy   = sum(diag(P)),
    off_by_two = sum(P[abs(row(P) - col(P)) == 2]),
    kappa_linear    = wkappa(P, "linear"),
    kappa_quadratic = wkappa(P, "quadratic"))
}

# ---- regenerate each model's test-set predictions -------------------
# Mirrors scripts 14, 15 and 16 exactly; see the verification step below.
PRED_VARS <- c("LOG_HINCP", "EMPLOY", "AGE_GRP", "HHTYPE", "HH_SIZE",
               "EDUC", "RACE_ETH", "STRUCTURE", "REGION_NAME")

predict_category <- function(o)
  apply(o, 1, function(r) { k <- which(r > 0.5); if (length(k)) max(k) else 1L })

get_spec <- function(tag) {
  vars <- if (tag == "with_income") PRED_VARS else setdiff(PRED_VARS, "LOG_HINCP")
  d    <- an[stats::complete.cases(an[, vars]), ]
  list(vars = vars, d = d, ite = which(d$SET == "test"))
}

preds <- list()

for (tag in c("with_income", "no_income")) {
  sp <- get_spec(tag); d <- sp$d; ite <- sp$ite; te <- d[ite, ]

  # --- POM ---------------------------------------------------------
  m <- readRDS(file.path("output", paste0("pom_pred_", tag, ".rds")))
  preds[[paste0("pom_", tag)]] <-
    list(obs = te$BURDEN3, pred = predict(m, newdata = te, type = "class"),
         w = te$WGTP, rows = te$.row)

  # --- Frank & Hall trees -------------------------------------------
  tr <- readRDS(file.path("output", paste0("tree_pred_", tag, ".rds")))
  p1 <- predict(tr$tree_30, newdata = te, type = "prob")[, "TRUE"]
  p2 <- predict(tr$tree_50, newdata = te, type = "prob")[, "TRUE"]
  P  <- cbind(1 - p1, p1 - p2, p2)
  P[P < 0] <- 0
  P  <- P / rowSums(P)
  preds[[paste0("tree_", tag)]] <-
    list(obs = te$BURDEN3,
         pred = factor(lv[max.col(P, ties.method = "first")], levels = lv, ordered = TRUE),
         w = te$WGTP, rows = te$.row)

  # --- Cheng network -------------------------------------------------
  nn <- readRDS(file.path("output", paste0("nnet_pred_", tag, ".rds")))
  X  <- stats::model.matrix(stats::as.formula(paste("~", paste(sp$vars, collapse = " + "))),
                            data = d)[, -1, drop = FALSE]
  cont <- intersect(c("LOG_HINCP", "HH_SIZE"), colnames(X))
  itr  <- which(d$SET == "train")
  for (v in cont) {
    mu <- mean(X[itr, v]); sdv <- stats::sd(X[itr, v])
    X[, v] <- (X[, v] - mu) / sdv
  }
  o <- predict(nn$model, newdata = X[ite, , drop = FALSE])
  preds[[paste0("nnet_", tag)]] <-
    list(obs = te$BURDEN3,
         pred = factor(lv[predict_category(o)], levels = lv, ordered = TRUE),
         w = te$WGTP, rows = te$.row)
}

# --- baseline --------------------------------------------------------
# Script 13 scored the baseline on every test household. Scripts 14-16 drop
# rows with any missing predictor before scoring. The baseline exists only to
# be compared against those models, so it belongs on THEIR row set; that is
# what is used here, and the difference from the published value is reported
# below rather than hidden.
sp <- get_spec("with_income"); te <- sp$d[sp$ite, ]
majority <- names(which.max(tapply(te$WGTP, te$BURDEN3, sum)))
preds[["baseline"]] <- list(obs = te$BURDEN3,
  pred = factor(rep(majority, nrow(te)), levels = lv, ordered = TRUE),
  w = te$WGTP, rows = te$.row)

te_all <- an[an$SET == "test", ]                 # script 13's definition
maj_all <- names(which.max(tapply(te_all$WGTP, te_all$BURDEN3, sum)))
base_all <- metrics(te_all$BURDEN3,
                    factor(rep(maj_all, nrow(te_all)), levels = lv, ordered = TRUE),
                    te_all$WGTP)
cat("\nbaseline row sets: models ", format(nrow(te), big.mark = ","),
    " households, script 13 used ", format(nrow(te_all), big.mark = ","),
    " (", nrow(te_all) - nrow(te), " with a missing predictor)\n", sep = "")

stamp("predictions regenerated for ", length(preds), " specifications")

# ---- VERIFY against the published table -----------------------------
pub <- read.csv(file.path("output", "final_predictive_metrics.csv"),
                stringsAsFactors = FALSE)
KEYMAP <- c(baseline = "baseline",
            pom_with_income = "pom_income", tree_with_income = "tree_income",
            nnet_with_income = "nnet_income", pom_no_income = "pom_no_income",
            tree_no_income = "tree_no_income", nnet_no_income = "nnet_no_income")

cat("\n=== verification against final_predictive_metrics.csv ===\n")
point <- list(); bad <- character()
for (k in names(preds)) {
  p <- preds[[k]]
  point[[k]] <- metrics(p$obs, p$pred, p$w)
  row <- pub[pub$key == KEYMAP[[k]], ]
  if (!nrow(row)) { bad <- c(bad, paste(k, "not in published table")); next }
  chk <- c(accuracy = row$accuracy, off_by_two = row$off_by_two,
           kappa_linear = row$kappa_linear, kappa_quadratic = row$kappa_quadratic)
  d <- max(abs(point[[k]] - chk))
  if (k == "baseline" && d >= 1e-8) {
    # Explained above: a different row set, not a drifted prediction path.
    # It is only acceptable if nothing changes at the precision reported.
    same <- all(round(point[[k]], 4) == round(chk, 4))
    cat(sprintf("  %-18s max |diff| = %.2e  ROW-SET (published used all test rows)\n", k, d))
    cat(sprintf("                     published %.6f -> model row set %.6f\n",
                chk["accuracy"], point[[k]]["accuracy"]))
    cat(sprintf("                     agreement at 4 dp: %s\n", if (same) "yes" else "NO"))
    if (!same) bad <- c(bad, paste(k, "- differs at the precision reported"))
    next
  }
  cat(sprintf("  %-18s max |diff| = %.2e  %s\n", k, d, if (d < 1e-8) "OK" else "MISMATCH"))
  if (d >= 1e-8) bad <- c(bad, k)
}
if (length(bad))
  stop("point estimates disagree with the published table for: ",
       paste(bad, collapse = ", "),
       "\nthe prediction path has drifted; no standard errors written")
cat("all model point estimates reproduce the published table exactly\n")

# ---- replicate estimates -------------------------------------------
stamp("computing 80 replicate estimates per specification")
REP <- list()
for (k in names(preds)) {
  p  <- preds[[k]]
  ri <- p$rows                             # explicit index into `an`
  stopifnot(!anyNA(ri), max(ri) <= nrow(RWM))
  W  <- RWM[ri, , drop = FALSE]
  REP[[k]] <- t(vapply(seq_len(80),
                       function(r) metrics(p$obs, p$pred, W[, r]),
                       numeric(4)))
  cat("  ", k, " done\n", sep = "")
}

se_of <- function(k) {
  th <- point[[k]]
  sqrt(SCALE * colSums(sweep(REP[[k]], 2, th, "-")^2))
}

out <- do.call(rbind, lapply(names(preds), function(k) {
  th <- point[[k]]; se <- se_of(k)
  data.frame(key = KEYMAP[[k]], metric = names(th),
             estimate = as.numeric(th), se = as.numeric(se),
             lower = as.numeric(th - TCRIT * se),
             upper = as.numeric(th + TCRIT * se),
             row.names = NULL, stringsAsFactors = FALSE)
}))
write.csv(round_df(out, 5), file.path("output", "final_predictive_intervals.csv"),
          row.names = FALSE)

cat("\n=== metrics with design-based 95% intervals ===\n")
print(round_df(out), row.names = FALSE)

# ---- pairwise differences -------------------------------------------
# The difference is computed within each replicate, so its standard error
# accounts for the correlation between two models scored on the same
# households. Comparing two overlapping intervals would not.
PAIRS <- list(c("nnet_with_income","pom_with_income"),
              c("nnet_with_income","tree_with_income"),
              c("tree_with_income","pom_with_income"),
              c("nnet_no_income","pom_no_income"),
              c("tree_no_income","pom_no_income"))

dif <- do.call(rbind, lapply(PAIRS, function(pr) {
  a <- pr[1]; b <- pr[2]
  dth <- point[[a]] - point[[b]]
  dse <- sqrt(SCALE * colSums((sweep(REP[[a]] - REP[[b]], 2, dth, "-"))^2))
  data.frame(comparison = paste(KEYMAP[[a]], "-", KEYMAP[[b]]),
             metric = names(dth), difference = as.numeric(dth), se = as.numeric(dse),
             lower = as.numeric(dth - TCRIT * dse),
             upper = as.numeric(dth + TCRIT * dse),
             crosses_zero = (dth - TCRIT*dse) <= 0 & (dth + TCRIT*dse) >= 0,
             row.names = NULL, stringsAsFactors = FALSE)
}))
write.csv(round_df(dif, 5), file.path("output", "final_predictive_differences.csv"),
          row.names = FALSE)

cat("\n=== pairwise differences, same replicate (correlation accounted for) ===\n")
print(round_df(dif), row.names = FALSE)

cat("\ndesign df =", DF, "  t(0.975) =", round(TCRIT, 4), "\n")
cat("done in", round(difftime(Sys.time(), t0, units = "mins"), 1), "min\n")
sink(); close(con)
cat("\nFinished. Log in output/predictive_intervals_log.txt\n")
