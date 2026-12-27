# ============================================================
# Runs the simulation from the command line, with no app.
#
#   Rscript r/run_simulation.R                       uses shared/defaults.json
#   Rscript r/run_simulation.R my_inputs.json        uses your inputs file
#   Rscript r/run_simulation.R my_inputs.json out.csv    also saves every run
# ============================================================

args <- commandArgs(trailingOnly = TRUE)
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
here <- dirname(normalizePath(gsub("~+~", " ", script, fixed = TRUE)))
source(file.path(here, "model.R"))

inputs_path <- if (length(args) >= 1) args[1] else file.path(here, "..", "shared", "defaults.json")
inputs <- read_inputs(inputs_path)
draws <- run_simulation(inputs)
s <- summarise_npv(draws$npv)

cat(sprintf("This project makes money in %.1f%% of %s simulations.\n\n",
            100 * s$share_positive, format(s$simulations, big.mark = ",", scientific = FALSE)))
cat("NPV in $M\n")
cat(sprintf("  Average          %8.2f\n", s$average))
cat(sprintf("  Median           %8.2f\n", s$median))
cat(sprintf("  5th percentile   %8.2f\n", s$p5))
cat(sprintf("  95th percentile  %8.2f\n", s$p95))
cat(sprintf("  Royalties deducted before tax: %s\n\n", if (inputs$deduct_royalties) "yes" else "no"))

cat("What drives the result (rank correlation with NPV)\n")
drivers <- rank_drivers(draws)
cat(sprintf("  %-20s %6.2f\n", drivers$input, drivers$effect), sep = "")

if (length(args) >= 2) {
  write.csv(draws, args[2], row.names = FALSE)
  cat("\nSaved every run to", args[2], "\n")
}
