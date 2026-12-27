# ============================================================
# model.R: the calculation. No app or screen code in here.
# Follows docs/model_spec.md, the same as the Excel version.
#
# All costs are entered as POSITIVE numbers, in $M.
# Rates are decimals (0.35 means 35%). Odds are percents (40 means 40%).
# ============================================================

MACRS_7 <- c(0.1429, 0.2449, 0.1749, 0.1249, 0.0893, 0.0892, 0.0893, 0.0446)

MAX_SIMULATIONS <- 200000

# Which numbers each input needs. Used to check a loaded inputs file.
INPUT_FIELDS <- list(
  land            = c("low", "mid", "high", "odds_low", "odds_mid", "odds_high"),
  royalties       = c("low", "mode", "high"),
  capital         = c("average", "stdev"),
  working_capital = c("min", "max"),
  startup         = c("average", "stdev"),
  sales           = c("low", "mode", "high"),
  production      = c("low", "mode", "high"),
  tax             = c("rate_low", "odds_low", "rate_high", "odds_high"),
  interest        = c("min", "max")
)

INPUT_LABELS <- c(
  land = "Land", royalties = "Royalties", capital = "Depreciable capital",
  working_capital = "Working capital", startup = "Startup costs",
  sales = "Sales revenue", production = "Production costs",
  tax = "Tax rate", interest = "Interest rate"
)

# ------------------------------------------------------------
# NPV over 15 years. Works on one project or on thousands at once,
# because every input can be a single number or a whole column.
# ------------------------------------------------------------
project_npv <- function(capital, land, royalties, working_capital, startup,
                        sales, production, tax, interest,
                        deduct_royalties = TRUE,
                        deduct_startup = TRUE, sell_land = TRUE) {
  # Decisions built in (see docs/model_spec.md):
  #  1. Royalties are deducted before tax when deduct_royalties is TRUE.
  #  2. A loss year earns a tax benefit that year (assumes other company profits).
  #  3. Startup costs are deducted in year 2, when they are paid.
  #  4. Land is sold in year 15 at its purchase price, so there is no gain to tax.
  # deduct_startup and sell_land exist so the fixed-case tests can turn them off.

  # Year 1: half the capital, plus land
  npv <- -(0.5 * capital + land)

  # Year 2: the other half, plus working capital and startup costs
  cash <- -(0.5 * capital + working_capital + startup)
  if (deduct_startup) cash <- cash + startup * tax
  npv <- npv + cash / (1 + interest)

  # Years 3 to 15: operating years
  for (year in 3:15) {
    ramp <- if (year == 3) 0.5 else if (year == 4) 0.8 else 1
    depreciation <- if (year <= 10) capital * MACRS_7[year - 2] else 0

    taxable <- ramp * (sales - production) - depreciation
    if (deduct_royalties) taxable <- taxable - royalties

    # Depreciation lowers tax but is not cash, so add it back
    cash <- taxable * (1 - tax) + depreciation
    if (!deduct_royalties) cash <- cash - royalties

    if (year == 15) {
      cash <- cash + working_capital
      if (sell_land) cash <- cash + land
    }
    npv <- npv + cash / (1 + interest)^(year - 1)
  }
  npv
}

# ------------------------------------------------------------
# Random draws, one function per distribution
# ------------------------------------------------------------
draw_discrete <- function(n, values, odds) {
  # Picks positions, not values: sample() treats a single number as a range
  values[sample.int(length(values), n, replace = TRUE, prob = odds)]
}

draw_uniform <- function(n, min, max) runif(n, min, max)

# Normal, redrawn if negative (decision 5)
draw_normal <- function(n, average, stdev) {
  x <- rnorm(n, average, stdev)
  while (any(negative <- x < 0)) {
    x[negative] <- rnorm(sum(negative), average, stdev)
  }
  x
}

draw_pert <- function(n, low, mode, high) {
  if (high == low) return(rep(low, n))          # avoids dividing by zero
  a <- 1 + 4 * (mode - low) / (high - low)
  b <- 1 + 4 * (high - mode) / (high - low)
  low + (high - low) * rbeta(n, a, b)
}

draw_triangular <- function(n, low, mode, high) {
  if (high == low) return(rep(low, n))          # avoids dividing by zero
  u <- runif(n)
  ifelse(u < (mode - low) / (high - low),
         low + sqrt(u * (high - low) * (mode - low)),
         high - sqrt((1 - u) * (high - low) * (high - mode)))
}

# ------------------------------------------------------------
# Input check. Returns one message per problem, or character(0) if all is well.
# ------------------------------------------------------------
check_inputs <- function(inputs) {
  is_number <- function(x) is.numeric(x) && length(x) == 1 && is.finite(x)

  # First: is every number there?
  missing <- character(0)
  for (name in names(INPUT_FIELDS)) {
    if (!is.list(inputs[[name]])) {
      missing <- c(missing, paste0(INPUT_LABELS[[name]], " is missing."))
      next
    }
    for (field in INPUT_FIELDS[[name]]) {
      if (!is_number(inputs[[name]][[field]])) {
        missing <- c(missing, sprintf("%s: %s needs a number.", INPUT_LABELS[[name]],
                                      gsub("_", " ", field)))
      }
    }
  }
  if (!is_number(inputs$simulations)) missing <- c(missing, "Number of simulations needs a number.")
  if (!is_number(inputs$seed)) missing <- c(missing, "Seed needs a number.")
  if (!is.logical(inputs$deduct_royalties) || length(inputs$deduct_royalties) != 1 ||
      is.na(inputs$deduct_royalties)) {
    missing <- c(missing, "Deduct royalties must be true or false.")
  }
  if (length(missing) > 0) return(missing)

  # Then: do the numbers make sense?
  problems <- character(0)
  add <- function(bad, message) if (bad) problems <<- c(problems, message)

  land <- inputs$land
  add(min(land$low, land$mid, land$high) < 0, "Land costs can't be negative.")
  add(min(land$odds_low, land$odds_mid, land$odds_high) < 0, "Land odds can't be negative.")
  add(abs(land$odds_low + land$odds_mid + land$odds_high - 100) > 0.001, "Land odds must add to 100.")

  for (name in c("royalties", "sales", "production")) {
    x <- inputs[[name]]
    add(x$low < 0, paste0(INPUT_LABELS[[name]], " can't be negative."))
    add(x$low > x$mode || x$mode > x$high,
        paste0(INPUT_LABELS[[name]], ": low, mode and high must be in order."))
  }
  for (name in c("capital", "startup")) {
    x <- inputs[[name]]
    add(x$average < 0, paste0(INPUT_LABELS[[name]], ": the average can't be negative."))
    add(x$stdev < 0, paste0(INPUT_LABELS[[name]], ": the standard deviation can't be negative."))
  }

  wc <- inputs$working_capital
  add(wc$min < 0, "Working capital can't be negative.")
  add(wc$min > wc$max, "Working capital: min is above max.")

  tax <- inputs$tax
  add(min(tax$odds_low, tax$odds_high) < 0, "Tax odds can't be negative.")
  add(abs(tax$odds_low + tax$odds_high - 100) > 0.001, "Tax odds must add to 100.")
  add(min(tax$rate_low, tax$rate_high) < 0 || max(tax$rate_low, tax$rate_high) >= 1,
      "Tax rates must be from 0% to less than 100%.")

  int <- inputs$interest
  add(min(int$min, int$max) < 0 || max(int$min, int$max) >= 1,
      "Interest rates must be from 0% to less than 100%.")
  add(int$min > int$max, "Interest rate: min is above max.")

  add(inputs$simulations < 1 || inputs$simulations > MAX_SIMULATIONS ||
        inputs$simulations != round(inputs$simulations),
      sprintf("Number of simulations must be a whole number from 1 to %s.",
              format(MAX_SIMULATIONS, big.mark = ",", scientific = FALSE)))
  add(abs(inputs$seed) > 1e9 || inputs$seed != round(inputs$seed),
      "Seed must be a whole number up to 1,000,000,000.")
  problems
}

# ------------------------------------------------------------
# The simulation: one row per run, with every draw and its NPV
# ------------------------------------------------------------
run_simulation <- function(inputs) {
  problems <- check_inputs(inputs)
  if (length(problems) > 0) stop(paste(problems, collapse = "\n"), call. = FALSE)

  # Same seed + same inputs = same results every time
  set.seed(inputs$seed)
  n <- inputs$simulations
  i <- inputs

  draws <- data.frame(
    land = draw_discrete(n, c(i$land$low, i$land$mid, i$land$high),
                         c(i$land$odds_low, i$land$odds_mid, i$land$odds_high)),
    royalties = draw_pert(n, i$royalties$low, i$royalties$mode, i$royalties$high),
    capital = draw_normal(n, i$capital$average, i$capital$stdev),
    working_capital = draw_uniform(n, i$working_capital$min, i$working_capital$max),
    startup = draw_normal(n, i$startup$average, i$startup$stdev),
    sales = draw_pert(n, i$sales$low, i$sales$mode, i$sales$high),
    production = draw_triangular(n, i$production$low, i$production$mode, i$production$high),
    tax = draw_discrete(n, c(i$tax$rate_low, i$tax$rate_high), c(i$tax$odds_low, i$tax$odds_high)),
    interest = draw_uniform(n, i$interest$min, i$interest$max)
  )
  draws$npv <- with(draws, project_npv(capital, land, royalties, working_capital, startup,
                                       sales, production, tax, interest,
                                       deduct_royalties = i$deduct_royalties))
  draws
}

# ------------------------------------------------------------
# Results
# ------------------------------------------------------------
summarise_npv <- function(npv) {
  list(
    simulations    = length(npv),
    share_positive = mean(npv > 0),
    average        = mean(npv),
    median         = median(npv),
    p5             = quantile(npv, 0.05, names = FALSE),
    p95            = quantile(npv, 0.95, names = FALSE)
  )
}

# Which inputs drive the result most.
# Rank correlation with NPV: 0 means no link. Near 1 or -1 means a strong link.
# Positive: a higher input goes with a higher NPV. Negative: with a lower NPV.
rank_drivers <- function(draws) {
  names <- setdiff(names(draws), "npv")
  effect <- vapply(names, function(name) {
    x <- draws[[name]]
    # An input that never changes, or a single run, can't be ranked
    if (length(unique(x)) < 2 || length(unique(draws$npv)) < 2) return(0)
    cor(x, draws$npv, method = "spearman")
  }, numeric(1))
  out <- data.frame(input = unname(INPUT_LABELS[names]), effect = unname(effect))
  out[order(-abs(out$effect)), , drop = FALSE]
}

# ------------------------------------------------------------
# Reading and writing inputs files (JSON)
# ------------------------------------------------------------
read_inputs <- function(path) {
  inputs <- tryCatch(jsonlite::fromJSON(path, simplifyVector = TRUE),
                     error = function(e) stop("This isn't a readable JSON inputs file.", call. = FALSE))
  if (!is.list(inputs)) stop("This isn't an inputs file for this tool.", call. = FALSE)
  problems <- check_inputs(inputs)
  if (length(problems) > 0) stop(paste(problems, collapse = "\n"), call. = FALSE)
  inputs
}

write_inputs <- function(inputs, path) {
  writeLines(jsonlite::toJSON(inputs, auto_unbox = TRUE, pretty = TRUE, digits = NA), path)
}
