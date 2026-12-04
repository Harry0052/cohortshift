#!/usr/bin/env Rscript
# Run the real CohortShift engine over the committed NHANES aggregate tables and
# write one JSON file for the demo (demo/public/data/cohortshift.json).
# The demo only displays this file; it never recomputes the engine's results.
#
#   Rscript scripts/build_demo_data.R [output.json]

args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
root <- normalizePath(file.path(dirname(file_arg), ".."), mustWork = TRUE)
for (name in c("limits.R", "errors.R", "json.R", "bins.R", "schema.R", "margins.R",
               "bounds.R", "compare.R", "report.R", "cli.R", "stats.R")) {
  source(file.path(root, "R", name), local = FALSE)
}
out_path <- commandArgs(trailingOnly = TRUE)
out_path <- if (length(out_path)) out_path[[1L]] else file.path(root, "demo", "public", "data", "cohortshift.json")

nh <- file.path(root, "inst", "extdata", "nhanes")
manifest <- jsonlite::fromJSON(file.path(nh, "manifest.json"), simplifyVector = FALSE)
measures <- names(manifest$measures)
pops <- names(manifest$populations)
tbl <- function(m, p, role, kind) file.path(nh, sprintf("%s_%s_%s_%s.csv", m, p, role, kind))

cell_order <- list(c("age_65_plus", "severe"), c("age_65_plus", "not_severe"),
                   c("under_65", "severe"), c("under_65", "not_severe"))
num <- function(x) if (is.null(x)) NA else x

pack_result <- function(res) {
  stopifnot(isTRUE(res$ok))
  cells <- lapply(res$intersections, function(r) {
    list(age = r$stratum_a, severity = r$stratum_b, evidence = r$evidence,
         count_status = r$count_status,
         study = list(count = num(r$study_count), low = num(r$study_count_low), high = num(r$study_count_high)),
         target = list(count = num(r$target_count), low = num(r$target_count_low), high = num(r$target_count_high)),
         gap = num(r$difference_pp), gap_low = num(r$difference_pp_low), gap_high = num(r$difference_pp_high))
  })
  margins <- lapply(res$marginals, function(r) {
    list(variable = r$variable, stratum = r$stratum, study_count = r$study_count,
         study_n = r$study_denominator, target_count = r$target_count,
         target_n = r$target_denominator, gap = r$difference_pp)
  })
  inf <- marginal_inference(res)
  list(marginals = margins, cells = cells, coverage = res$coverage,
       provenance = list(study = res$provenance$study_source_ref, target = res$provenance$target_source_ref,
                         scenario = res$scenario_id),
       inference = lapply(seq_len(nrow(inf)), function(i) as.list(inf[i, ])))
}

results <- list()
for (m in measures) for (s in pops) for (t in pops) for (j in 0:1) {
  res <- compare_files(
    tbl(m, s, "study", "marginal"), tbl(m, t, "target", "marginal"),
    if (j == 1L) tbl(m, s, "study", "joint"), if (j == 1L) tbl(m, t, "target", "joint")
  )
  results[[paste(m, s, t, j, sep = "|")]] <- pack_result(res)
}

# Custom target mixes on a 10-point grid, run through the engine as target scenarios.
steps <- seq(0, 100, by = 10)
tmp <- file.path(tempdir(), "scenarios")
dir.create(tmp)
custom <- list()
for (m in measures) {
  def <- manifest$measures[[m]]$definition_id
  for (a in steps) for (v in steps) {
    id <- sprintf("scenario-%s-age%03d-sev%03d", m, a, v)
    rows <- data.frame(
      schema_version = 1L, population = "target",
      variable = rep(c("age", "severity"), each = 2L),
      stratum = c("under_65", "age_65_plus", "not_severe", "severe"),
      count = c(100L - a, a, 100L - v, v), denominator = 100L, table_id = id,
      source_ref = paste0("scenario:custom-mix:", id), missingness = "observed",
      measurement_window = "nhanes-2009-2012",
      definition_id = c("age.exact.v1", "age.exact.v1", def, def), stringsAsFactors = FALSE
    )
    utils::write.csv(rows, file.path(tmp, paste0(id, ".csv")), row.names = FALSE, quote = FALSE)
  }
  for (s in pops) for (j in 0:1) {
    key <- paste(m, s, j, sep = "|")
    grid <- list()
    for (a in steps) for (v in steps) {
      id <- sprintf("scenario-%s-age%03d-sev%03d", m, a, v)
      res <- compare_files(
        tbl(m, s, "study", "marginal"), tbl(m, "all", "target", "marginal"),
        if (j == 1L) tbl(m, s, "study", "joint"), NULL, file.path(tmp, paste0(id, ".csv"))
      )
      stopifnot(isTRUE(res$ok))
      cells <- lapply(cell_order, function(co) {
        for (r in res$intersections) if (r$stratum_a == co[[1L]] && r$stratum_b == co[[2L]]) {
          return(list(substr(r$evidence, 1L, 1L), r$difference_pp_low, r$difference_pp_high, r$difference_pp))
        }
      })
      cells <- lapply(cells, function(x) lapply(x, num))
      grid[[sprintf("%d|%d", a, v)]] <- list(
        age_gap = res$marginals[[which(vapply(res$marginals, function(r) r$stratum == "age_65_plus", logical(1)))]]$difference_pp,
        sev_gap = res$marginals[[which(vapply(res$marginals, function(r) r$stratum == "severe", logical(1)))]]$difference_pp,
        cells = cells
      )
    }
    custom[[key]] <- grid
  }
}

git <- tryCatch(system2("git", c("-C", root, "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE), error = function(e) "unknown")
doc <- list(
  schema_version = 1L,
  generated_by = "scripts/build_demo_data.R using the CohortShift R engine",
  source = manifest$source,
  measures = lapply(names(manifest$measures), function(k) c(list(key = k), manifest$measures[[k]])),
  populations = lapply(names(manifest$populations), function(k) list(key = k, label = manifest$populations[[k]]$label)),
  results = results,
  custom = custom,
  custom_steps = steps
)
dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
writeLines(jsonlite::toJSON(doc, auto_unbox = TRUE, null = "null", na = "null", digits = NA), out_path)
cat(sprintf("wrote %s (%d results, %d custom grids, %.0f KB)\n", out_path, length(results), length(custom), file.size(out_path) / 1024))
