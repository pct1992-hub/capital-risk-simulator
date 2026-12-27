# ============================================================
# Replays the saved Excel run in R, using the same random numbers.
#
# Excel and R have different random number generators, so the same seed gives
# different draws. This script copies VBA's generator, feeds its numbers through
# the R model, and compares all 1,000 NPVs with the ones Excel saved.
# If the models are the same, every run should match.
#
# From the project folder:  Rscript comparison/replay_excel_run.R
# ============================================================

source("r/model.R")
inputs <- read_inputs("shared/defaults.json")
excel <- read.csv("comparison/excel_run_1000.csv")$npv
n <- length(excel)

# --- VBA's Rnd: each number comes from the one before -----------------------
M <- 2^24
next_seed <- function(s) {
  a <- 1140671485 %% M                       # split in two so R keeps every digit
  (((a %/% 4096 * s) %% 4096) * 4096 + (a %% 4096) * s + 12820163) %% M
}
start <- next_seed(0x8000BF)                 # what "Rnd -1" does
middle <- 0x4045                             # what "Randomize 42" puts in the upper 16 bits
seed <- middle * 256 + start %% 256          # the lowest 8 bits stay as they were

u <- numeric(9 * n)
for (k in seq_along(u)) {
  seed <- next_seed(seed)
  u[k] <- seed / M
}
u <- matrix(u, ncol = 9, byrow = TRUE)       # modModel makes nine draws per run, in this order

# --- The same formulas as modModel, fed with those numbers ------------------
pert <- function(u, x) {
  a <- 1 + 4 * (x$mode - x$low) / (x$high - x$low)
  b <- 1 + 4 * (x$high - x$mode) / (x$high - x$low)
  x$low + (x$high - x$low) * qbeta(u, a, b)
}
triangular <- function(u, x) {
  ifelse(u < (x$mode - x$low) / (x$high - x$low),
         x$low + sqrt(u * (x$high - x$low) * (x$mode - x$low)),
         x$high - sqrt((1 - u) * (x$high - x$low) * (x$high - x$mode)))
}
i <- inputs
land <- ifelse(u[, 1] < i$land$odds_low / 100, i$land$low,
               ifelse(u[, 1] < (i$land$odds_low + i$land$odds_mid) / 100, i$land$mid, i$land$high))
capital <- qnorm(u[, 3], i$capital$average, i$capital$stdev)
startup <- qnorm(u[, 5], i$startup$average, i$startup$stdev)
stopifnot(all(capital >= 0), all(startup >= 0))   # no redraws happened in this run

draws <- data.frame(
  capital = capital, land = land, royalties = pert(u[, 2], i$royalties),
  working_capital = i$working_capital$min + u[, 4] * (i$working_capital$max - i$working_capital$min),
  startup = startup, sales = pert(u[, 6], i$sales), production = triangular(u[, 7], i$production),
  tax = ifelse(u[, 8] < i$tax$odds_low / 100, i$tax$rate_low, i$tax$rate_high),
  interest = i$interest$min + u[, 9] * (i$interest$max - i$interest$min))
npv <- do.call(project_npv, draws)

# Save the draws, so compare_python.py can feed the same ones to the Python model
write.csv(format(draws, digits = 17, trim = TRUE), "comparison/excel_run_1000_draws.csv",
          row.names = FALSE, quote = FALSE)

gap <- max(abs(npv - excel))
cat(sprintf("Runs compared:         %d\n", n))
cat(sprintf("Largest difference:    %.1e ($M)\n", gap))
cat(sprintf("Positive, Excel and R: %.1f%% and %.1f%%\n", 100 * mean(excel > 0), 100 * mean(npv > 0)))
cat(if (gap < 1e-6) "PASS: R and Excel agree on every run.\n" else "FAIL: at least one run differs.\n")
