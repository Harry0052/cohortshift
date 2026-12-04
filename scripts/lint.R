#!/usr/bin/env Rscript
# Lint the R sources with lintr (configuration in .lintr). Exits 1 on any finding.
files <- c(list.files(c("R", "scripts"), pattern = "\\.R$", full.names = TRUE), "bin/cohortshift.R")
found <- unlist(lapply(files, function(f) lintr::lint(f)), recursive = FALSE)
if (length(found)) {
  print(found)
  quit(status = 1L)
}
cat(sprintf("lintr: %d files clean\n", length(files)))
