#!/usr/bin/env Rscript
# Ground-truth check on the real NHANES aggregates: for every joint table, the
# bounds computed from the margins alone must contain the exact joint count.
# Prints a markdown table; exits 1 if any cell falls outside its bounds.
#
#   Rscript scripts/validate_real.R

args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
root <- normalizePath(file.path(dirname(file_arg), ".."), mustWork = TRUE)
for (name in c("limits.R", "errors.R", "json.R", "bins.R", "schema.R", "margins.R", "bounds.R", "compare.R")) {
  source(file.path(root, "R", name), local = FALSE)
}
nh <- file.path(root, "inst", "extdata", "nhanes")
files <- list.files(nh, pattern = "_marginal\\.csv$")
rows <- list()
for (f in files) {
  joint <- sub("_marginal\\.csv$", "_joint.csv", f)
  base <- sub("_marginal\\.csv$", "", f)
  parts <- strsplit(base, "_", fixed = TRUE)[[1L]]
  # Compare the table with itself on both sides: the bounds side uses margins
  # only, the exact side uses the joint. The study/target pairing is irrelevant here.
  withheld <- compare_files(file.path(nh, f), file.path(nh, f))
  exact <- compare_files(file.path(nh, f), file.path(nh, f), file.path(nh, joint), file.path(nh, joint))
  stopifnot(isTRUE(withheld$ok), isTRUE(exact$ok))
  n <- withheld$marginals[[1L]]$study_denominator
  for (cell in exact$intersections) {
    b <- Filter(function(r) r$stratum_a == cell$stratum_a && r$stratum_b == cell$stratum_b, withheld$intersections)[[1L]]
    truth <- cell$study_count
    ma <- Filter(function(r) r$stratum == cell$stratum_a, exact$marginals)[[1L]]$study_count
    mb <- Filter(function(r) r$stratum == cell$stratum_b, exact$marginals)[[1L]]$study_count
    rows[[length(rows) + 1L]] <- data.frame(
      table = base, cell = paste(cell$stratum_a, cell$stratum_b, sep = " x "),
      truth = truth, low = b$study_count_low, high = b$study_count_high, n = n,
      inside = truth >= b$study_count_low && truth <= b$study_count_high,
      width_share = (b$study_count_high - b$study_count_low) / n,
      indep_err_share = abs(ma * mb / n - truth) / n,
      stringsAsFactors = FALSE
    )
  }
}
d <- do.call(rbind, rows)
cat(sprintf("tables: %d, cells checked: %d, cells inside their bounds: %d\n", length(files), nrow(d), sum(d$inside)))
cat(sprintf("mean bound width as share of N: %.3f (median %.3f, max %.3f)\n", mean(d$width_share), median(d$width_share), max(d$width_share)))
cat(sprintf("mean absolute error of the independence guess as share of N: %.3f (max %.3f)\n", mean(d$indep_err_share), max(d$indep_err_share)))
if (!all(d$inside)) quit(status = 1L)
