# =====================================================================
# CONTINGENCY - a faster replicate-weight ordinal fit.
#
# svyolr() refits from scratch for every replicate, so each of the 81 fits
# pays full optimiser cost. Replicate estimates are, by construction, very
# close to the full-sample estimate, so starting each replicate fit at the
# full-sample coefficients cuts the iteration count sharply.
#
# The variance is the Census SDR formula, unchanged:
#     Var = (4/80) * SUM_r (theta_r - theta)^2
#
# DO NOT USE THIS FOR REPORTED RESULTS UNTIL IT HAS BEEN VALIDATED against
# svyolr() on Model 1. validate_against() below does that check; the two
# must agree to several decimal places on both coefficients and SEs.
# =====================================================================

library(survey)
library(MASS)

fast_svyolr <- function(formula, design, verbose = TRUE) {
  d  <- design$variables
  mf <- stats::model.frame(formula, d, na.action = stats::na.pass)
  ok <- stats::complete.cases(mf)

  w  <- as.numeric(weights(design, "sampling"))[ok]
  rw <- weights(design, "analysis")[ok, , drop = FALSE]
  R  <- ncol(rw)

  # polr() evaluates `weights` in the FORMULA's environment, not this one, so
  # the weight vector must live in the data frame and the formula must be
  # re-homed here. (Passing a local vector silently fails: "object 'w' not found".)
  d <- d[ok, , drop = FALSE]
  f <- formula
  environment(f) <- environment()

  t0 <- proc.time()["elapsed"]
  d$.wt <- w
  main  <- MASS::polr(f, data = d, weights = .wt, Hess = FALSE, method = "logistic")
  theta <- c(main$coefficients, main$zeta)
  if (verbose) cat("full-sample fit:", round(proc.time()["elapsed"] - t0), "s;",
                   length(theta), "parameters;", nrow(d), "records\n")

  reps <- matrix(NA_real_, R, length(theta), dimnames = list(NULL, names(theta)))
  for (r in seq_len(R)) {
    d$.wt <- rw[, r]
    m <- try(MASS::polr(f, data = d, weights = .wt, start = theta,
                        Hess = FALSE, method = "logistic"), silent = TRUE)
    if (inherits(m, "try-error"))
      m <- MASS::polr(f, data = d, weights = .wt, Hess = FALSE, method = "logistic")
    reps[r, ] <- c(m$coefficients, m$zeta)
    if (verbose && r %% 20 == 0)
      cat("  replicate", r, "/", R, "(", round(proc.time()["elapsed"] - t0), "s )\n")
  }

  dev <- sweep(reps, 2, theta, "-")
  V   <- (4 / R) * crossprod(dev)            # Census SDR variance
  structure(list(coefficients = theta, vcov = V, se = sqrt(diag(V)),
                 replicates = reps, formula = formula, n = nrow(d),
                 elapsed = unname(proc.time()["elapsed"] - t0)),
            class = "fast_svyolr")
}

print.fast_svyolr <- function(x, ...) {
  tab <- cbind(Value = x$coefficients, `Std. Error` = x$se,
               `t value` = x$coefficients / x$se)
  cat("\nfast_svyolr:", deparse(x$formula), "\nn =", x$n,
      " elapsed =", round(x$elapsed), "s\n\n")
  print(round(tab, 5))
  invisible(x)
}

# --- validation: must reproduce svyolr() on the same model ---------------
validate_against <- function(svyolr_rds, design) {
  m  <- readRDS(svyolr_rds)
  f  <- formula(m$terms)
  fm <- fast_svyolr(f, design)
  a  <- c(m$coefficients, m$zeta)
  b  <- fm$coefficients[names(a)]
  sa <- sqrt(diag(vcov(m)))[names(a)]
  sb <- fm$se[names(a)]
  cmp <- data.frame(svyolr = a, fast = b, coef_diff = b - a,
                    se_svyolr = sa, se_fast = sb, se_diff = sb - sa)
  print(round(cmp, 6))
  cat("\nmax |coef diff| =", max(abs(cmp$coef_diff)),
      "\nmax |SE diff|   =", max(abs(cmp$se_diff)), "\n")
  cat(if (max(abs(cmp$se_diff)) < 1e-3) "VALIDATED - safe to use for Model 3\n"
      else "MISMATCH - do not use; report this\n")
  invisible(cmp)
}

if (sys.nframe() == 0) {
  des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
  des_an <- subset(des, !is.na(BURDEN3))
  validate_against(file.path("output", "model1.rds"), des_an)
}
