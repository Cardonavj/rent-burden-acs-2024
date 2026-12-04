# =====================================================================
# Phase 7 - estimates for the public dashboard.
#
# Every number the dashboard shows is a weighted estimate with a
# design-based standard error computed from the 80 replicate weights,
# so the dashboard can carry a margin of error on its face rather than
# in documentation.
#
# Proportions, not model fits, so this runs in minutes rather than the
# hours svyolr() needs.
#
# Writes: output/dash_<var>.csv, output/dash_headline.csv,
#         output/dash_state.csv
# =====================================================================

while (sink.number() > 0) sink()

library(survey)

stopifnot(dir.exists("output"))
t0 <- Sys.time()

des <- readRDS(file.path("data", "processed", "renter_design_lean.rds"))
des_an <- subset(des, !is.na(BURDEN3))

LV <- c("Not burdened (<30%)", "Burdened (30-49%)", "Severely burdened (>=50%)")
unexpected <- setdiff(na.omit(unique(as.character(des_an$variables$BURDEN3))), LV)
if (length(unexpected))
  stop("unexpected BURDEN3 level(s): ", paste(unexpected, collapse = " | "))

# Indicator columns give svyby clean, predictable output names.
# Income bands are rebuilt from LOG_HINCP, which is log(HINCP_ADJ) exactly.
des_an <- update(des_an,
  B_NOT = as.integer(BURDEN3 == "Not burdened (<30%)"),
  B_MOD = as.integer(BURDEN3 == "Burdened (30-49%)"),
  B_SEV = as.integer(BURDEN3 == "Severely burdened (>=50%)"),
  INC_Q = cut(exp(LOG_HINCP),
              breaks = c(-Inf, 20000, 40000, 60000, 100000, Inf),
              labels = c("< $20k", "$20-40k", "$40-60k", "$60-100k", "$100k +")))

f <- ~B_NOT + B_MOD + B_SEV
WANT <- c("B_NOT", "B_MOD", "B_SEV")

# svyby has named its standard-error columns differently across survey
# versions (se.B_NOT, se1, or a bare se block). Locate them rather than
# assuming a spelling: estimates by name, then the SE block that follows.
grab <- function(d) {
  nm <- names(d)
  i_est <- match(WANT, nm)
  if (anyNA(i_est))
    stop("svyby estimate columns not found; got: ", paste(nm, collapse = ", "))
  i_se <- match(paste0("se.", WANT), nm)
  if (anyNA(i_se)) i_se <- max(i_est) + seq_along(WANT)
  if (max(i_se) > ncol(d))
    stop("svyby SE columns not found; got: ", paste(nm, collapse = ", "))
  list(est = d[, i_est, drop = FALSE], se = d[, i_se, drop = FALSE])
}

# ---- headline -------------------------------------------------------
mn <- svymean(f, des_an)
tt <- svytotal(f, des_an)
headline <- data.frame(
  category   = LV,
  share      = as.numeric(mn),
  share_se   = as.numeric(SE(mn)),
  households = as.numeric(tt),
  hh_se      = as.numeric(SE(tt)))
write.csv(headline, file.path("output", "dash_headline.csv"), row.names = FALSE)
cat("headline written; base =", format(sum(headline$households), big.mark = ","), "\n")

# ---- by each predictor ----------------------------------------------
VARS <- list(
  INC_Q       = "Household income (2024 dollars)",
  AGE_BAND    = "Age of householder",
  RACE_ETH    = "Race and ethnicity of householder",
  HHTYPE      = "Household type",
  EDUC        = "Educational attainment of householder",
  EMPLOY      = "Employment status of householder",
  STRUCTURE   = "Units in structure",
  REGION_NAME = "Census region")

for (v in names(VARS)) {
  cat("  ", v, " ... ", sep = "")
  by  <- as.formula(paste0("~", v))
  sh  <- svyby(f, by, des_an, svymean,  na.rm = TRUE)
  ct  <- svyby(f, by, des_an, svytotal, na.rm = TRUE)
  if (v == names(VARS)[1]) cat("[svyby columns: ", paste(names(sh), collapse = ", "), "] ", sep = "")
  g <- grab(sh); k <- grab(ct)
  out <- data.frame(
    variable   = v,
    label      = VARS[[v]],
    level      = as.character(sh[[v]]),
    not_share  = g$est[[1]], not_se = g$se[[1]],
    mod_share  = g$est[[2]], mod_se = g$se[[2]],
    sev_share  = g$est[[3]], sev_se = g$se[[3]],
    households = k$est[[1]] + k$est[[2]] + k$est[[3]],
    stringsAsFactors = FALSE)
  write.csv(out, file.path("output", paste0("dash_", tolower(v), ".csv")),
            row.names = FALSE)
  cat(nrow(out), "levels\n")
}

# ---- by state -------------------------------------------------------
cat("   STATE ... ")
sh <- svyby(f, ~STATE, des_an, svymean,  na.rm = TRUE)
ct <- svyby(f, ~STATE, des_an, svytotal, na.rm = TRUE)
g <- grab(sh); k <- grab(ct)
out <- data.frame(
  state      = as.character(sh$STATE),
  not_share  = g$est[[1]], not_se = g$se[[1]],
  mod_share  = g$est[[2]], mod_se = g$se[[2]],
  sev_share  = g$est[[3]], sev_se = g$se[[3]],
  households = k$est[[1]] + k$est[[2]] + k$est[[3]],
  stringsAsFactors = FALSE)
write.csv(out, file.path("output", "dash_state.csv"), row.names = FALSE)
cat(nrow(out), "states\n")

cat("\ndone in", round(difftime(Sys.time(), t0, units = "mins"), 1), "min\n")
cat("design df =", degf(des_an), "\n")
