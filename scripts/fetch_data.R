#!/usr/bin/env Rscript
# Fetch the NHANES 2009-2012 survey file, verify its SHA-256, and write the
# AGGREGATE tables CohortShift reads. Only counts leave this script: the
# downloaded file holds one row per participant and is never committed
# (data/raw/ is git-ignored).
#
#   Rscript scripts/fetch_data.R            # download if needed, verify, aggregate
#   Rscript scripts/fetch_data.R --check    # verify committed aggregates against manifest
#
# Source order: the canonical publisher (CDC/NCHS) is tried first. Its files
# are SAS transport files, not this R object, so a byte-identical check is not
# possible, and the CDC host is blocked in some environments. The fallback is
# the R object NHANESraw from the NHANES R package repository on GitHub, whose
# SHA-256 is pinned below. The aggregation is identical either way.

args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
root <- normalizePath(file.path(dirname(file_arg), ".."), mustWork = TRUE)

RAW_URLS <- c(
  "https://raw.githubusercontent.com/ProjectMOSAIC/NHANES/master/data/NHANESraw.rda"
)
RAW_SHA256 <- "f93a21ad0e492f5bc492ac5b96ac81cdb9171b190ac149981f6ce8f9ebdea2e4"
RAW_PATH <- file.path(root, "data", "raw", "NHANESraw.rda")
OUT_DIR <- file.path(root, "inst", "extdata", "nhanes")
MANIFEST <- file.path(OUT_DIR, "manifest.json")
WINDOW <- "nhanes-2009-2012"

sha256 <- function(path) {
  out <- system2("sha256sum", shQuote(path), stdout = TRUE)
  strsplit(out, " ", fixed = TRUE)[[1L]][[1L]]
}

# Population (who is counted) and measure (what "severe" means) definitions.
POPULATIONS <- list(
  all = list(label = "All adults", keep = function(d) rep(TRUE, nrow(d))),
  female = list(label = "Women", keep = function(d) d$Gender == "female"),
  male = list(label = "Men", keep = function(d) d$Gender == "male"),
  black = list(label = "Black adults", keep = function(d) d$Race1 == "Black"),
  hispanic = list(label = "Hispanic adults", keep = function(d) d$Race1 %in% c("Hispanic", "Mexican")),
  white = list(label = "White adults", keep = function(d) d$Race1 == "White")
)
MEASURES <- list(
  hypertension2 = list(
    label = "Stage 2 hypertension",
    definition_id = "severity.binary.v1",
    rule = "mean systolic >= 140 or mean diastolic >= 90 mmHg (2017 ACC/AHA stage 2 threshold), measured, not a diagnosis",
    complete = function(d) !is.na(d$BPSysAve) & !is.na(d$BPDiaAve),
    severe = function(d) d$BPSysAve >= 140 | d$BPDiaAve >= 90
  ),
  obesity2 = list(
    label = "Class II or III obesity",
    definition_id = "severity.binary.v2",
    rule = "measured BMI >= 35 kg/m2 (WHO class II threshold)",
    complete = function(d) !is.na(d$BMI),
    severe = function(d) d$BMI >= 35
  )
)

get_raw <- function() {
  if (file.exists(RAW_PATH) && identical(sha256(RAW_PATH), RAW_SHA256)) {
    return(invisible(RAW_PATH))
  }
  dir.create(dirname(RAW_PATH), recursive = TRUE, showWarnings = FALSE)
  for (url in RAW_URLS) {
    ok <- tryCatch(
      utils::download.file(url, RAW_PATH, mode = "wb", quiet = TRUE) == 0L,
      error = function(e) FALSE, warning = function(w) FALSE
    )
    if (ok && identical(sha256(RAW_PATH), RAW_SHA256)) {
      message("downloaded and verified ", url)
      return(invisible(RAW_PATH))
    }
  }
  stop("Could not obtain NHANESraw.rda with SHA-256 ", RAW_SHA256, call. = FALSE)
}

marginal_rows <- function(pop, counts, n, id, ref, measure) {
  # counts: named list(age = c(under_65=, age_65_plus=), severity = c(not_severe=, severe=))
  rows <- list()
  for (variable in names(counts)) {
    def <- if (variable == "age") "age.exact.v1" else measure$definition_id
    for (stratum in names(counts[[variable]])) {
      rows[[length(rows) + 1L]] <- data.frame(
        schema_version = 1L, population = pop, variable = variable, stratum = stratum,
        count = counts[[variable]][[stratum]], denominator = n, table_id = id,
        source_ref = ref, missingness = "observed", measurement_window = WINDOW,
        definition_id = def, stringsAsFactors = FALSE
      )
    }
  }
  do.call(rbind, rows)
}

joint_rows <- function(pop, cells, n, id, ref, margin_id, measure) {
  rows <- list()
  for (a in c("age_65_plus", "under_65")) {
    for (b in c("severe", "not_severe")) {
      rows[[length(rows) + 1L]] <- data.frame(
        schema_version = 1L, population = pop, variable_a = "age", stratum_a = a,
        variable_b = "severity", stratum_b = b, count = cells[[a]][[b]], denominator = n,
        table_id = id, source_ref = ref, missingness = "observed", measurement_window = WINDOW,
        definition_id_a = "age.exact.v1", definition_id_b = measure$definition_id,
        margin_table_id = margin_id, stringsAsFactors = FALSE
      )
    }
  }
  do.call(rbind, rows)
}

aggregate_one <- function(d, mkey, pkey, role) {
  m <- MEASURES[[mkey]]
  p <- POPULATIONS[[pkey]]
  d <- d[d$Age >= 18 & m$complete(d) & p$keep(d), , drop = FALSE]
  d$old <- ifelse(d$Age >= 65, "age_65_plus", "under_65")
  d$sev <- ifelse(m$severe(d), "severe", "not_severe")
  weight <- if (role == "study") rep(1, nrow(d)) else d$WTMEC2YR / 2 # two cycles pooled
  cells <- list()
  for (a in c("age_65_plus", "under_65")) {
    cells[[a]] <- list()
    for (b in c("severe", "not_severe")) {
      cells[[a]][[b]] <- as.numeric(round(sum(weight[d$old == a & d$sev == b])))
    }
  }
  n <- sum(unlist(cells))
  counts <- list(
    age = c(under_65 = sum(unlist(cells$under_65)), age_65_plus = sum(unlist(cells$age_65_plus))),
    severity = c(
      not_severe = cells$under_65$not_severe + cells$age_65_plus$not_severe,
      severe = cells$under_65$severe + cells$age_65_plus$severe
    )
  )
  base <- sprintf("nhanes-2009-12.%s.%s.%s", mkey, pkey, role)
  ref <- sprintf("nhanes:2009-2012:%s:%s:%s", mkey, pkey, role)
  list(
    marginal = marginal_rows(role, counts, n, paste0(base, ".margins"), ref, m),
    joint = joint_rows(role, cells, n, paste0(base, ".joint"), ref, paste0(base, ".margins"), m)
  )
}

write_all <- function() {
  e <- new.env()
  load(get_raw(), envir = e)
  d <- e$NHANESraw
  dir.create(OUT_DIR, recursive = TRUE, showWarnings = FALSE)
  files <- character()
  for (mkey in names(MEASURES)) {
    for (pkey in names(POPULATIONS)) {
      for (role in c("study", "target")) {
        out <- aggregate_one(d, mkey, pkey, role)
        stem <- sprintf("%s_%s_%s", mkey, pkey, role)
        for (kind in c("marginal", "joint")) {
          path <- file.path(OUT_DIR, sprintf("%s_%s.csv", stem, kind))
          utils::write.csv(out[[kind]], path, row.names = FALSE, quote = FALSE)
          files <- c(files, path)
        }
      }
    }
  }
  entries <- lapply(sort(files), function(f) {
    list(path = sub(paste0(root, "/"), "", f, fixed = TRUE), bytes = file.size(f), sha256 = sha256(f))
  })
  meta <- list(
    schema_version = 1L,
    source = list(
      name = "NHANES 2009-2010 and 2011-2012 (NCHS/CDC), R object NHANESraw from the NHANES R package",
      url = RAW_URLS[[1L]], raw_sha256 = RAW_SHA256,
      raw_license = "NHANES data are U.S. government public-domain survey data; the R package that redistributes them is GPL (>= 2)",
      study_counts = "unweighted examined participants aged 18 or older with a complete measurement",
      target_counts = "survey-weighted persons (WTMEC2YR / 2 for two pooled cycles), rounded per cell"
    ),
    measures = lapply(MEASURES, function(m) m[c("label", "definition_id", "rule")]),
    populations = lapply(POPULATIONS, function(p) p["label"]),
    files = entries
  )
  writeLines(.manifest_json(meta), MANIFEST)
  message("wrote ", length(files), " aggregate files to ", OUT_DIR)
}

.manifest_json <- function(x) jsonlite::toJSON(x, auto_unbox = TRUE, pretty = TRUE)

check_all <- function() {
  m <- jsonlite::fromJSON(MANIFEST, simplifyVector = FALSE)
  bad <- 0L
  for (f in m$files) {
    got <- sha256(file.path(root, f$path))
    if (!identical(got, f$sha256)) {
      bad <- bad + 1L
      message("MISMATCH ", f$path)
    }
  }
  if (bad > 0L) quit(status = 1L)
  message("checksums ok: ", length(m$files), " files")
}

if (any(commandArgs(trailingOnly = TRUE) == "--check")) check_all() else write_all()
