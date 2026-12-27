# ============================================================
# Tests for model.R. From the project folder, run:
#   Rscript -e "testthat::test_file('r/tests/test_model.R')"
# ============================================================

library(testthat)
source(test_path("..", "model.R"))

defaults <- read_inputs(test_path("..", "..", "shared", "defaults.json"))
N <- 200000

fixed_case <- function(...) {
  project_npv(capital = 40, land = 10, royalties = 15, working_capital = 18.5, startup = 15,
              sales = 45, production = 8, tax = 0.35, interest = 0.12, ...)
}

# --- Fixed case: must match Excel to two decimals ---------------------------
test_that("fixed cases match the Excel answers", {
  expect_equal(round(fixed_case(), 2), 10.27)
  expect_equal(round(fixed_case(deduct_royalties = FALSE), 2), -19.84)
  expect_equal(round(fixed_case(deduct_startup = FALSE, sell_land = FALSE), 2), 3.53)
  expect_equal(round(fixed_case(deduct_royalties = FALSE, deduct_startup = FALSE,
                                sell_land = FALSE), 2), -26.58)
})

test_that("a column of projects gives the same answers as one at a time", {
  both <- project_npv(c(40, 50), 10, 15, 18.5, 15, 45, 8, c(0.35, 0.40), 0.12)
  expect_equal(both[1], fixed_case())
  expect_equal(both[2], project_npv(50, 10, 15, 18.5, 15, 45, 8, 0.40, 0.12))
})

test_that("each input moves NPV in the sensible direction", {
  base <- fixed_case()
  expect_lt(project_npv(41, 10, 15, 18.5, 15, 45, 8, 0.35, 0.12), base)  # more capital
  expect_lt(project_npv(40, 11, 15, 18.5, 15, 45, 8, 0.35, 0.12), base)  # dearer land
  expect_lt(project_npv(40, 10, 16, 18.5, 15, 45, 8, 0.35, 0.12), base)  # more royalties
  expect_lt(project_npv(40, 10, 15, 19.5, 15, 45, 8, 0.35, 0.12), base)  # more working capital
  expect_lt(project_npv(40, 10, 15, 18.5, 16, 45, 8, 0.35, 0.12), base)  # more startup
  expect_gt(project_npv(40, 10, 15, 18.5, 15, 46, 8, 0.35, 0.12), base)  # more sales
  expect_lt(project_npv(40, 10, 15, 18.5, 15, 45, 9, 0.35, 0.12), base)  # dearer production
})

test_that("depreciation rates add to 100%", expect_equal(sum(MACRS_7), 1))

# --- Each input alone: stays in its limits, average where it should be ------
test_that("every draw stays in its limits and averages correctly", {
  set.seed(1)
  near <- function(x, target, sd) expect_lt(abs(mean(x) - target), 5 * sd / sqrt(N))

  x <- draw_discrete(N, c(5, 10, 20), c(40, 20, 40))
  expect_setequal(unique(x), c(5, 10, 20))
  expect_lt(abs(mean(x == 5) - 0.4), 0.01)
  expect_lt(abs(mean(x == 10) - 0.2), 0.01)

  for (r in list(c(5, 15, 20), c(40, 45, 55))) {
    x <- draw_pert(N, r[1], r[2], r[3])
    expect_true(all(x >= r[1] & x <= r[3]))
    near(x, (r[1] + 4 * r[2] + r[3]) / 6, sd(x))
  }

  x <- draw_triangular(N, 6, 8, 9)
  expect_true(all(x >= 6 & x <= 9))
  near(x, 23 / 3, sd(x))
  expect_lt(abs(sd(x) - sqrt((36 + 64 + 81 - 48 - 54 - 72) / 18)), 0.01)

  x <- draw_uniform(N, 14, 23)
  expect_true(all(x >= 14 & x <= 23))
  near(x, 18.5, sd(x))

  x <- draw_normal(N, 15, 3)
  near(x, 15, 3)
  expect_lt(abs(sd(x) - 3), 0.05)
})

test_that("royalties can pass the mode, which V9 never allowed", {
  set.seed(1)
  expect_gt(mean(draw_pert(N, 5, 15, 20) > 15), 0.3)
})

test_that("negative normal draws are redrawn, not set to zero", {
  set.seed(1)
  x <- draw_normal(N, 5, 10)
  expect_true(all(x >= 0))
  expect_lt(mean(x == 0), 0.001)
  # Known average of a normal distribution cut off at zero
  expect_lt(abs(mean(x) - (5 + 10 * dnorm(-0.5) / (1 - pnorm(-0.5)))), 0.1)
})

test_that("inputs with no spread give a constant", {
  expect_equal(draw_pert(3, 7, 7, 7), rep(7, 3))
  expect_equal(draw_triangular(3, 7, 7, 7), rep(7, 3))
  expect_equal(draw_normal(3, 7, 0), rep(7, 3))
  expect_equal(draw_uniform(3, 7, 7), rep(7, 3))
})

# --- Full simulation --------------------------------------------------------
test_that("the simulation lands near the results in the specification", {
  big <- modifyList(defaults, list(simulations = N))
  s <- summarise_npv(run_simulation(big)$npv)
  expect_lt(abs(s$share_positive - 0.731), 0.006)
  expect_lt(abs(s$average - 11.59), 0.25)
  expect_lt(abs(s$median - 10.91), 0.3)
  expect_lt(abs(s$p5 - -16.79), 0.4)
  expect_lt(abs(s$p95 - 42.43), 0.5)

  s <- summarise_npv(run_simulation(modifyList(big, list(deduct_royalties = FALSE)))$npv)
  expect_lt(abs(s$share_positive - 0.197), 0.006)
  expect_lt(abs(s$average - -18.19), 0.3)
})

test_that("the same seed repeats and a new seed doesn't", {
  a <- run_simulation(defaults)
  expect_identical(a, run_simulation(defaults))
  expect_false(identical(a$npv, run_simulation(modifyList(defaults, list(seed = 7)))$npv))
})

test_that("edge cases run", {
  one <- run_simulation(modifyList(defaults, list(simulations = 1)))
  expect_equal(nrow(one), 1)
  expect_silent(rank_drivers(one))
  flat <- modifyList(defaults, list(sales = list(low = 45, mode = 45, high = 45)))
  d <- rank_drivers(run_simulation(flat))
  expect_equal(d$effect[d$input == "Sales revenue"], 0)
})

# --- Driver ranking ---------------------------------------------------------
test_that("drivers are sorted by strength and have the right sign", {
  d <- rank_drivers(run_simulation(defaults))
  expect_equal(nrow(d), 9)
  expect_false(is.unsorted(rev(abs(d$effect))))
  expect_gt(d$effect[d$input == "Sales revenue"], 0)
  expect_true(all(d$effect[d$input != "Sales revenue"] < 0))
})

# --- Input checks -----------------------------------------------------------
test_that("defaults pass and bad inputs get a clear message", {
  expect_length(check_inputs(defaults), 0)
  bad <- function(change) paste(check_inputs(modifyList(defaults, change)), collapse = " ")
  expect_match(bad(list(land = list(odds_low = 50))), "Land odds must add to 100")
  expect_match(bad(list(sales = list(low = 60))), "Sales revenue: low, mode and high")
  expect_match(bad(list(interest = list(min = 0.2))), "min is above max")
  expect_match(bad(list(capital = list(stdev = -1))), "standard deviation")
  expect_match(bad(list(tax = list(rate_low = 35))), "Tax rates")
  expect_match(bad(list(capital = list(average = NA_real_))), "average needs a number")
  expect_match(bad(list(simulations = 1.5)), "whole number")
  expect_match(bad(list(royalties = "x")), "Royalties is missing")
  expect_error(run_simulation(modifyList(defaults, list(simulations = 0))), "Number of simulations")
})

test_that("inputs survive being saved and loaded", {
  path <- tempfile(fileext = ".json")
  write_inputs(modifyList(defaults, list(deduct_royalties = FALSE)), path)
  back <- read_inputs(path)
  expect_false(back$deduct_royalties)
  expect_equal(run_simulation(back)$land, run_simulation(defaults)$land)
  writeLines("not json", path)
  expect_error(read_inputs(path), "JSON")
  writeLines("[1, 2]", path)
  expect_error(read_inputs(path), "inputs file")
})
