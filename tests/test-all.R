args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args_all, value = TRUE)
if (length(file_arg) != 1L) {
  stop("Run tests with Rscript tests/test-all.R")
}
root <- normalizePath(file.path(dirname(sub("^--file=", "", file_arg[[1L]])), ".."))
sources <- c(
  "limits.R", "errors.R", "json.R", "bins.R", "schema.R",
  "margins.R", "bounds.R", "compare.R", "report.R", "cli.R", "stats.R"
)
for (name in sources) {
  source(file.path(root, "R", name), local = FALSE)
}

failures <- character()
pass <- 0L
check <- function(expr, label) {
  value <- tryCatch(expr, error = function(err) err)
  if (inherits(value, "error") || !isTRUE(value)) {
    detail <- if (inherits(value, "error")) conditionMessage(value) else "was not TRUE"
    failures <<- c(failures, sprintf("%s (%s)", label, detail))
  } else {
    pass <<- pass + 1L
  }
}

has_category <- function(result, category) {
  any(vapply(result$errors, function(err) identical(err$category, category), logical(1)))
}
has_text <- function(result, pattern) {
  any(vapply(result$errors, function(err) grepl(pattern, err$message), logical(1)))
}

fixture <- function(...) file.path(root, "inst", "fixtures", ...)
study <- validate_marginal_file(fixture("proof", "study_marginals.csv"))
target <- validate_marginal_file(fixture("proof", "target_marginals.csv"))
check(isTRUE(study$ok), "study marginals are valid")
check(isTRUE(target$ok), "target marginals are valid")
check(identical(study$population, "study"), "study population label")
check(identical(sum(study$data$count[study$data$variable == "age"]), 100), "study age counts sum to 100")

study_joint <- validate_joint_file(fixture("proof", "study_joint.csv"), study)
target_joint <- validate_joint_file(fixture("proof", "target_joint.csv"), target)
check(isTRUE(study_joint$ok), "study joint reproduces margins")
check(isTRUE(target_joint$ok), "target joint reproduces margins")
zero_cell <- study_joint$data$count[study_joint$data$stratum_a == "age_65_plus" & study_joint$data$stratum_b == "severe"]
check(identical(zero_cell, 0), "exact study intersection keeps the observed zero")

suppressed <- validate_joint_file(fixture("status", "suppressed_joint.csv"), study)
check(isTRUE(suppressed$ok), "suppressed joint cell is accepted and is not rewritten")
suppressed_count <- suppressed$data$count[suppressed$data$stratum_a == "age_65_plus" & suppressed$data$stratum_b == "severe"]
check(length(suppressed_count) == 1L && is.na(suppressed_count), "suppressed cell has no numeric count")

overlap <- validate_marginal_file(fixture("invalid", "overlapping_age.csv"))
check(!isTRUE(overlap$ok) && has_category(overlap, "partition") && has_text(overlap, "overlap"), "overlapping age bands are rejected")

unsupported <- validate_marginal_file(fixture("invalid", "unsupported_age.csv"))
check(!isTRUE(unsupported$ok) && has_text(unsupported, "does not interpolate"), "unsupported age bucket is rejected")

negative <- validate_marginal_file(fixture("invalid", "negative_count.csv"))
check(!isTRUE(negative$ok) && has_category(negative, "bounds") && has_text(negative, "negative"), "negative count is rejected")

row_level <- validate_marginal_file(fixture("invalid", "row_level.csv"))
check(!isTRUE(row_level$ok) && has_category(row_level, "row_level"), "individual identifier column is rejected")

mismatch <- validate_joint_file(fixture("invalid", "joint_mismatch.csv"), study)
check(!isTRUE(mismatch$ok) && has_category(mismatch, "joint") && has_text(mismatch, "severe"), "joint that misses the severe margin is rejected")

missing_file <- validate_marginal_file(fixture("proof", "no-such.csv"))
check(!isTRUE(missing_file$ok) && has_category(missing_file, "schema"), "missing file is rejected")

big <- tempfile(fileext = ".csv")
writeLines(c("schema_version", paste(rep("x", .CS_MAX_BYTES), collapse = "")), big)
oversize <- validate_marginal_file(big)
check(!isTRUE(oversize$ok) && has_category(oversize, "resource"), "oversized file is rejected")
unlink(big)

manifest_path <- fixture("manifest.json")
manifest <- paste(readLines(manifest_path, warn = FALSE), collapse = "\n")
for (rel in c(
  "proof/study_marginals.csv",
  "proof/target_marginals.csv",
  "proof/study_joint.csv",
  "proof/target_joint.csv",
  "invalid/overlapping_age.csv",
  "invalid/joint_mismatch.csv",
  "status/suppressed_joint.csv"
)) {
  digest <- unname(tools::md5sum(file.path(root, "inst", "fixtures", rel)))
  check(grepl(digest, manifest, fixed = TRUE), paste("manifest lists", rel))
}

cli <- function(args) {
  err <- tempfile()
  out <- suppressWarnings(system2(
    "Rscript",
    c(file.path(root, "bin", "cohortshift.R"), args),
    stdout = TRUE,
    stderr = err
  ))
  status <- attr(out, "status")
  if (is.null(status)) status <- 0L
  list(status = status, stdout = paste(out, collapse = "\n"), stderr = paste(readLines(err, warn = FALSE), collapse = "\n"))
}

valid_cli <- cli(c("validate", fixture("proof", "study_marginals.csv")))
check(valid_cli$status == 0L && grepl("\"ok\":true", valid_cli$stdout, fixed = TRUE), "CLI accepts the valid fixture")
check(!grepl("rejected", valid_cli$stderr), "valid fixture does not write a rejection")

invalid_cli <- cli(c("validate", fixture("invalid", "overlapping_age.csv")))
check(invalid_cli$status == 3L && grepl("\"ok\":false", invalid_cli$stdout, fixed = TRUE), "CLI rejects overlapping ages")
check(grepl("overlap", invalid_cli$stderr) && grepl("Hint:", invalid_cli$stderr), "CLI explains the overlap on stderr")

joint_cli <- cli(c(
  "validate", fixture("proof", "study_marginals.csv"),
  "--joints", fixture("invalid", "joint_mismatch.csv")
))
check(joint_cli$status == 3L && grepl("joint", joint_cli$stderr), "CLI rejects the mismatched joint")

help_cli <- cli("help")
check(help_cli$status == 0L && grepl("Usage:", help_cli$stdout), "help exits 0")
usage_cli <- cli("not-a-command")
check(usage_cli$status == 2L, "unknown command exits 2")

near <- function(actual, expected) {
  isTRUE(all.equal(actual, expected, tolerance = 0))
}
find_margin <- function(result, variable, stratum) {
  for (row in result$marginals) {
    if (identical(row$variable, variable) && identical(row$stratum, stratum)) {
      return(row)
    }
  }
  NULL
}
find_cell <- function(result, age, severity) {
  for (row in result$intersections) {
    if (identical(row$stratum_a, age) && identical(row$stratum_b, severity)) {
      return(row)
    }
  }
  NULL
}

withheld <- compare_files(fixture("proof", "study_marginals.csv"), fixture("proof", "target_marginals.csv"))
check(isTRUE(withheld$ok), "withheld-joint comparison runs")
age_gap <- find_margin(withheld, "age", "age_65_plus")
severe_gap <- find_margin(withheld, "severity", "severe")
check(near(age_gap$difference_pp, -20) && near(severe_gap$difference_pp, -20), "marginal gaps are -20 percentage points")
check(near(find_margin(withheld, "age", "under_65")$difference_pp, 20), "under-65 gap is +20")
check(near(find_margin(withheld, "severity", "not_severe")$difference_pp, 20), "not-severe gap is +20")
headline <- find_cell(withheld, "age_65_plus", "severe")
check(identical(headline$evidence, "bounded"), "withheld intersection is bounded")
check(is.null(headline$study_count) && is.null(headline$difference_pp), "withheld intersection has no point count")
check(near(headline$study_count_low, 0) && near(headline$study_count_high, 20), "study joint bound is 0 to 20")
check(near(headline$target_count_low, 0) && near(headline$target_count_high, 40), "target joint bound is 0 to 40")
check(near(headline$difference_pp_low, -40) && near(headline$difference_pp_high, 20), "joint gap bound is -40 to +20")
check(near(withheld$coverage$requested, 8) && near(withheld$coverage$identified, 4) && near(withheld$coverage$share, 0.5), "withheld coverage is 1/2")
complement <- find_cell(withheld, "under_65", "not_severe")
check(near(complement$study_count_low, 50) && near(complement$study_count_high, 70), "complement study bound")
check(near(complement$difference_pp_low, 0) && near(complement$difference_pp_high, 60), "complement gap bound")

exact <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  fixture("proof", "study_joint.csv"),
  fixture("proof", "target_joint.csv")
)
exact_cell <- find_cell(exact, "age_65_plus", "severe")
check(identical(exact_cell$evidence, "identified"), "exact joint is identified")
check(near(exact_cell$study_count, 0) && near(exact_cell$target_count, 25), "exact joint counts are 0 and 25")
check(near(exact_cell$difference_pp, -25), "exact joint gap is -25")
check(identical(exact_cell$study_count_status, "observed_zero"), "study zero stays an observed zero")
check(near(exact$coverage$identified, 8) && near(exact$coverage$share, 1), "exact coverage is 1")
check(near(find_cell(exact, "age_65_plus", "not_severe")$difference_pp, 5), "age 65+ and not severe gap is 5")
check(near(find_cell(exact, "under_65", "severe")$difference_pp, 5), "under 65 and severe gap is 5")
check(near(find_cell(exact, "under_65", "not_severe")$difference_pp, 15), "under 65 and not severe gap is 15")

suppressed_cmp <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  fixture("status", "suppressed_joint.csv"),
  NULL
)
suppressed_cell <- find_cell(suppressed_cmp, "age_65_plus", "severe")
check(identical(suppressed_cell$study_count_status, "suppressed"), "suppressed cell is not rewritten")
check(!identical(suppressed_cell$study_count_status, "observed_zero"), "suppressed cell is not an observed zero")
check(is.null(suppressed_cell$study_count), "suppressed cell has no numeric count")
check(identical(suppressed_cell$evidence, "bounded"), "suppressed cell keeps the marginal bounds")
check(near(suppressed_cell$difference_pp_low, -40) && near(suppressed_cell$difference_pp_high, 20), "suppressed cell does not collapse the bound")

severity_mismatch <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("invalid", "target_other_severity.csv")
)
check(!isTRUE(severity_mismatch$ok) && identical(severity_mismatch$category, "definition"), "different severity definitions are refused")
window_mismatch <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("invalid", "target_other_window.csv")
)
check(!isTRUE(window_mismatch$ok) && identical(window_mismatch$category, "definition"), "different measurement windows are refused")
bad_joint <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  fixture("invalid", "joint_mismatch.csv"),
  NULL
)
check(!isTRUE(bad_joint$ok) && has_category(bad_joint, "joint"), "compare rejects a joint that misses its margin")

summary_text <- render_summary(withheld)
check(grepl("Methodology:", summary_text, fixed = TRUE) && grepl("not an observed gap", summary_text, fixed = TRUE), "summary states methodology and that a bound is not observed")
check(grepl("-40", summary_text, fixed = TRUE) && grepl("synthetic:study-margins-v1", summary_text, fixed = TRUE), "summary keeps the bound and the source reference")

out_dir <- tempfile("cohortshift-proof-")
written <- write_comparison(withheld, out_dir)
proof_json <- paste(readLines(written$json, warn = FALSE), collapse = "\n")
check(isTRUE(written$ok) && grepl("\"difference_pp\":-20", proof_json, fixed = TRUE), "JSON export contains the marginal gap")
check(grepl("\"difference_pp_low\":-40", proof_json, fixed = TRUE) && grepl("\"difference_pp_high\":20", proof_json, fixed = TRUE), "JSON export contains the joint gap bounds")
escaped <- write_comparison(withheld, file.path(out_dir, "..", "escape"))
check(!isTRUE(escaped$ok) && identical(escaped$category, "resource"), "output path cannot climb out with ..")

compare_cli <- cli(c(
  "compare",
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  "--out",
  tempfile("cohortshift-cli-")
))
check(compare_cli$status == 0L && grepl("\"ok\":true", compare_cli$stdout, fixed = TRUE), "CLI compare writes the proof case")
exact_cli <- cli(c(
  "compare",
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  "--joints-study", fixture("proof", "study_joint.csv"),
  "--joints-target", fixture("proof", "target_joint.csv"),
  "--out", tempfile("cohortshift-exact-")
))
check(exact_cli$status == 0L, "CLI compare accepts the exact joint")
exact_dir <- sub(".*\"output\":\"([^\"]+)\".*", "\\1", exact_cli$stdout)
exact_body <- paste(readLines(file.path(exact_dir, "result.json"), warn = FALSE), collapse = "\n")
check(grepl("\"difference_pp\":-25", exact_body, fixed = TRUE) && grepl("observed_zero", exact_body, fixed = TRUE), "CLI exact joint reports -25 and an observed zero")
refuse_cli <- cli(c(
  "compare",
  fixture("proof", "study_marginals.csv"),
  fixture("invalid", "target_other_severity.csv"),
  "--out",
  tempfile("cohortshift-refuse-")
))
check(refuse_cli$status == 4L && grepl("refused", refuse_cli$stderr), "CLI refuses mismatched severity definitions")

base_cmp <- compare_files(fixture("proof", "study_marginals.csv"), fixture("proof", "target_marginals.csv"))
scenario_cmp <- compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  scenario_path = fixture("scenarios", "alternate_target.csv")
)
check(identical(scenario_cmp$scenario_id, "scenario-alternate-target"), "scenario id is recorded")
check(identical(scenario_cmp$provenance$study_source_ref, base_cmp$provenance$study_source_ref), "scenario keeps the study source")
check(identical(scenario_cmp$provenance$baseline_target_source_ref, "synthetic:target-margins-v1"), "scenario keeps the baseline target source")
check(identical(scenario_cmp$provenance$target_source_ref, "scenario:alternate-target-mix"), "scenario target source is the substitute mix")
for (stratum in c("age_65_plus", "under_65", "severe", "not_severe")) {
  variable <- if (grepl("severe", stratum)) "severity" else "age"
  left <- find_margin(base_cmp, variable, stratum)
  right <- find_margin(scenario_cmp, variable, stratum)
  check(near(left$study_count, right$study_count) && identical(left$study_source_ref, right$study_source_ref), paste("scenario preserves study", stratum))
}
check(near(find_margin(scenario_cmp, "age", "age_65_plus")$difference_pp, -40), "scenario changes the age gap to -40")
check(near(find_margin(scenario_cmp, "severity", "severe")$difference_pp, -20), "scenario leaves the severe gap at -20")
check(near(find_cell(scenario_cmp, "age_65_plus", "severe")$difference_pp_high, 10), "scenario widens only the target side of the bound")

html <- render_html(base_cmp)
check(grepl("viewport", html, fixed = TRUE) && grepl("Skip to findings", html, fixed = TRUE), "report has a viewport and a skip link")
check(grepl("Bounded, not observed", html, fixed = TRUE) && grepl("not an observed count", html, fixed = TRUE), "unknown intersections are labeled in words")
check(grepl("synthetic:study-margins-v1", html, fixed = TRUE) && grepl("Methodology", html, fixed = TRUE), "report shows the source and the method")
check(grepl("30/100", html, fixed = TRUE) && grepl("50/100", html, fixed = TRUE), "report shows counts beside denominators")
check(grepl("role=\"status\"", html, fixed = TRUE), "report announces coverage in a status region")

exact_html <- render_html(exact)
check(grepl("Observed zero", exact_html, fixed = TRUE) && grepl("-25", exact_html, fixed = TRUE), "HTML shows the observed zero and the -25 gap")
scenario_html <- render_html(scenario_cmp)
check(grepl("scenario-alternate-target", scenario_html, fixed = TRUE) && grepl("synthetic:study-margins-v1", scenario_html, fixed = TRUE), "scenario report names both the mix and the study source")

scenario_cli <- cli(c(
  "compare",
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv"),
  "--scenario", fixture("scenarios", "alternate_target.csv"),
  "--out", tempfile("cohortshift-scenario-")
))
check(scenario_cli$status == 0L && grepl("report.html", scenario_cli$stdout, fixed = TRUE), "CLI scenario writes the HTML report")

above <- validate_marginal_file(fixture("invalid", "count_above_denominator.csv"))
check(!isTRUE(above$ok) && has_category(above, "bounds"), "count above the denominator is rejected")

hidden <- compare_files(
  fixture("proof", "hidden_study_marginals.csv"),
  fixture("proof", "hidden_target_marginals.csv"),
  fixture("proof", "hidden_study_joint.csv"),
  fixture("proof", "hidden_target_joint.csv")
)
check(near(find_margin(hidden, "age", "age_65_plus")$difference_pp, 0), "matched margins can have a zero age gap")
check(near(find_margin(hidden, "severity", "severe")$difference_pp, 0), "matched margins can have a zero severity gap")
hidden_cell <- find_cell(hidden, "age_65_plus", "severe")
check(identical(hidden_cell$evidence, "identified") && near(hidden_cell$difference_pp, -50), "matched margins can hide a -50 point joint gap")
check(identical(hidden_cell$study_count_status, "observed_zero"), "the hidden-gap study cell is an observed zero")
check(grepl("not a treatment effect", render_summary(hidden), fixed = TRUE), "the report says the gap is not a treatment effect")

# Inference on the marginal gaps (hand-derived values).
inf <- marginal_inference(withheld)
inf_age <- inf[inf$variable == "age" & inf$stratum == "age_65_plus", ]
check(near(inf_age$gap_pp, -20), "inference keeps the -20 point gap")
check(isTRUE(all.equal(cohens_h(0.5, 0.5), 0)) && isTRUE(all.equal(cohens_h(1, 0.5), pi / 2)), "Cohen's h matches asin hand values")
wilson_zero <- .wilson_interval(0, 100, 0.95)
check(wilson_zero[["low"]] == 0 && isTRUE(all.equal(wilson_zero[["high"]], stats::qnorm(0.975)^2 / (100 + stats::qnorm(0.975)^2))), "Wilson interval for 0 of 100 matches z^2/(n+z^2)")
check(inf_age$gap_pp_low < inf_age$gap_pp && inf_age$gap_pp < inf_age$gap_pp_high, "the interval brackets the gap")
check(isTRUE(all.equal(stats::binom.test(50, 100, p = 0.5)$p.value, 1)), "exact test at the null share has p = 1")
check(inherits(tryCatch(marginal_inference(list(ok = FALSE)), error = function(e) e), "error"), "inference refuses a failed comparison")

# Real NHANES aggregates (inst/extdata/nhanes): every file validates and the margins bound the exact joint.
nh <- file.path(root, "inst", "extdata", "nhanes")
nh_files <- list.files(nh, pattern = "_marginal\\.csv$")
check(length(nh_files) == 24L, "24 NHANES marginal tables are committed")
nh_ok <- vapply(nh_files, function(f) isTRUE(validate_marginal_file(file.path(nh, f))$ok), logical(1))
check(all(nh_ok), "every NHANES marginal table passes schema validation")
nh_margin <- compare_files(
  file.path(nh, "hypertension2_black_study_marginal.csv"), file.path(nh, "hypertension2_all_target_marginal.csv")
)
nh_exact <- compare_files(
  file.path(nh, "hypertension2_black_study_marginal.csv"), file.path(nh, "hypertension2_all_target_marginal.csv"),
  file.path(nh, "hypertension2_black_study_joint.csv"), file.path(nh, "hypertension2_all_target_joint.csv")
)
nh_b <- find_cell(nh_margin, "age_65_plus", "severe")
nh_e <- find_cell(nh_exact, "age_65_plus", "severe")
check(identical(nh_b$evidence, "bounded") && identical(nh_e$evidence, "identified"), "NHANES cell is bounded without a joint and identified with one")
check(nh_e$study_count >= nh_b$study_count_low && nh_e$study_count <= nh_b$study_count_high, "the exact NHANES study count lies inside its Frechet bounds")
check(nh_e$target_count >= nh_b$target_count_low && nh_e$target_count <= nh_b$target_count_high, "the exact NHANES target count lies inside its Frechet bounds")

timing <- system.time(compare_files(
  fixture("proof", "study_marginals.csv"),
  fixture("proof", "target_marginals.csv")
))
check(timing[["elapsed"]] < 5, paste("demo compare finished in", timing[["elapsed"]], "seconds"))

cat(sprintf("Passed %s checks\n", pass))
if (length(failures)) {
  cat(paste(failures, collapse = "\n"), "\n", sep = "")
  quit(status = 1L)
}
quit(status = 0L)
