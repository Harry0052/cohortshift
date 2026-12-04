#!/usr/bin/env Rscript
# Line coverage of the R sources under tests/test-all.R using covr.
# Prints "coverage: <pct>" on the last line and writes coverage/coverage.txt.
args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
root <- normalizePath(file.path(dirname(file_arg), ".."), mustWork = TRUE)
setwd(root)
# test-all.R locates the repository through --file, so run it from a path inside the repo.
cov <- covr::file_coverage(
  source_files = list.files("R", pattern = "\\.R$", full.names = TRUE),
  test_files = "tests/test-all.R"
)
pct <- covr::percent_coverage(cov)
dir.create("coverage", showWarnings = FALSE)
writeLines(sprintf("%.1f", pct), "coverage/coverage.txt")
cat(sprintf("coverage: %.1f\n", pct))
