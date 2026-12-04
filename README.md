[![Live demo](https://img.shields.io/badge/live%20demo-open-1f5fd1)](https://harry0052.github.io/cohortshift/)
[![CI](https://github.com/Harry0052/cohortshift/actions/workflows/ci.yml/badge.svg)](https://github.com/Harry0052/cohortshift/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/github/v/release/Harry0052/cohortshift)](https://github.com/Harry0052/cohortshift/releases)
[![Coverage](https://img.shields.io/endpoint?url=https://harry0052.github.io/cohortshift/badges/coverage.json)](https://harry0052.github.io/cohortshift/)

**Live demo: https://harry0052.github.io/cohortshift/**

# CohortShift

Show which subgroup gaps between a study and its target population are observed, which are only bounded by the margins, and which aggregate data cannot resolve.

![CohortShift demo](docs/assets/demo.png)

CohortShift compares aggregate age and severity counts for a study population and a target population. It reports each marginal count beside its denominator, the study share minus the target share in percentage points (with a confidence interval, Cohen's h and an exact test), and whether each age-by-severity intersection is an exact count, a Fréchet range, or unavailable. It also reports coverage: the share of requested subgroups whose counts are identified.

The live demo runs the real R engine, at build time, on real aggregate tables from NHANES 2009 to 2012 (CDC/NCHS). It is **research software, not medical advice**: gaps describe cohort composition, not treatment effects, and no result is claimed to generalize.

## Features

- Schema validation and bin harmonisation: rejects row-level data, overlapping age bands, unequal severity definitions or measurement windows, and joint tables that do not reproduce a declared margin.
- Marginal gaps with a Wilson interval, Cohen's h and an exact binomial test (assumptions stated in `R/stats.R`).
- Intersection evidence: *identified* (exact joint), *bounded* (Fréchet bounds from the margins), with observed zero, suppressed, absent and unevaluable cells kept distinct.
- Target scenarios: substitute another target mix and keep study counts and study provenance untouched.
- Coverage measure and exports: `result.json`, `summary.txt`, `report.html`, and in the demo a CSV of assumptions and evidence.
- Accessible React demo (keyboard operable, axe clean, Lighthouse accessibility 100 on the build tested locally).

## Quickstart

```bash
git clone https://github.com/Harry0052/cohortshift.git && cd cohortshift
make demo          # runs the R engine on the NHANES tables, builds the site, serves it
```

Needs R 4.3 or newer with `jsonlite` (`sudo apt-get install r-base r-cran-jsonlite`) and Node 22. Set `DEMO_PORT` to change the port (default 4173). The command line tool needs only base R:

```bash
Rscript tests/test-all.R
Rscript bin/cohortshift.R compare \
  inst/extdata/nhanes/hypertension2_white_study_marginal.csv \
  inst/extdata/nhanes/hypertension2_all_target_marginal.csv --out out/nhanes
```

That writes `out/nhanes/report.html`, `result.json` and `summary.txt`.

## Usage examples

```bash
# With joint tables published: every intersection becomes an exact count
Rscript bin/cohortshift.R compare \
  inst/extdata/nhanes/hypertension2_white_study_marginal.csv \
  inst/extdata/nhanes/hypertension2_all_target_marginal.csv \
  --joints-study inst/extdata/nhanes/hypertension2_white_study_joint.csv \
  --joints-target inst/extdata/nhanes/hypertension2_all_target_joint.csv --out out/nhanes-exact

# Substitute another target mix (study counts and source stay as they were)
Rscript bin/cohortshift.R compare study_marginals.csv target_marginals.csv --scenario alternate_target.csv
```

```r
for (f in c("limits", "errors", "json", "bins", "schema", "margins", "bounds", "compare", "report", "cli", "stats")) {
  source(file.path("R", paste0(f, ".R")))
}
nh <- "inst/extdata/nhanes"
result <- compare_files(
  file.path(nh, "hypertension2_white_study_marginal.csv"),
  file.path(nh, "hypertension2_all_target_marginal.csv")
)
marginal_inference(result)  # gap, 95% interval, Cohen's h, exact test p-value
```

Expected for stage 2 hypertension, White adults against all adults (no joints): age 65+ gap +11.9 pp, stage 2 hypertension gap +2.0 pp, coverage 4 of 8. With joints, coverage is 8 of 8.

## Architecture

```mermaid
flowchart LR
  raw[(NHANESraw.rda<br/>pinned SHA-256)] --> fetch[scripts/fetch_data.R]
  fetch --> agg[inst/extdata/nhanes<br/>aggregate CSV + manifest]
  agg --> engine[R engine: validate, compare, bounds, stats, export]
  engine --> cli[bin/cohortshift.R CLI]
  engine --> build[scripts/build_demo_data.R]
  build --> json[cohortshift.json]
  json --> ui[React + TypeScript demo]
```

Details: `docs/ARCHITECTURE.md`. Foundation choices: `docs/foundation.md`. Data: `docs/data-sources.md`. Validation: `docs/validation.md`.

## Tests

| Command | What it runs |
| --- | --- |
| `Rscript tests/test-all.R` | 104 engine checks: hand-computed bounds, exact joint gap, mismatched joints, overlapping bands, status separation, scenario provenance, inference, NHANES tables |
| `Rscript scripts/coverage.R` | line coverage with covr (writes `coverage/coverage.txt`) |
| `Rscript scripts/validate_real.R` | bounds against the true joint counts in all 24 NHANES tables (96 of 96 inside) |
| `Rscript scripts/fetch_data.R --check` | checksums of the committed aggregate tables |
| `cd demo && npm test` | React component test (vitest) |
| `make e2e` | Playwright: asserts engine numbers in the built page, axe accessibility, keyboard use, phone width, no third-party requests |
| `make lint` | lintr and TypeScript |

## Supported platform

Linux x86_64 with R 4.3.3. The analysis engine needs only base R and the network is never used at run time. CI runs `ubuntu-latest` with R 4.3.3.

### CLI walk-through on the fictional proof fixture

1. Check the study table. This exits 0:

```bash
Rscript bin/cohortshift.R validate inst/fixtures/proof/study_marginals.csv
```

2. Run the demo command above and open `out/cohortshift/report.html`. The study source on the age 65+ row is `synthetic:study-margins-v1`, the `source_ref` value in `inst/fixtures/proof/study_marginals.csv`.

3. Substitute the predeclared target mix. The severe gap stays -20. The study source stays `synthetic:study-margins-v1`.

```bash
Rscript bin/cohortshift.R compare \
  inst/fixtures/proof/study_marginals.csv \
  inst/fixtures/proof/target_marginals.csv \
  --scenario inst/fixtures/scenarios/alternate_target.csv \
  --out out/scenario
```

4. Add the joint tables. Age 65+ and severe becomes an observed gap of -25 percentage points, and the study count of 0 is an observed zero:

```bash
Rscript bin/cohortshift.R compare \
  inst/fixtures/proof/study_marginals.csv \
  inst/fixtures/proof/target_marginals.csv \
  --joints-study inst/fixtures/proof/study_joint.csv \
  --joints-target inst/fixtures/proof/target_joint.csv \
  --out out/proof-exact
```

5. An invalid table exits 3 and explains how to fix it. A different severity definition or measurement window exits 4 and does not print a gap. Diagnostics go to standard error. JSON results go to standard output or to `result.json`.

```bash
Rscript bin/cohortshift.R compare \
  inst/fixtures/proof/study_marginals.csv \
  inst/fixtures/invalid/overlapping_age.csv
```

## Fixture terms

The files under `inst/fixtures/` are fictional hand-specified integers used only as unit-test vectors with hand-derived oracles (checksums in `inst/fixtures/manifest.json`). The demo and the NHANES tables use real data only (`docs/data-sources.md`).

## Tech stack

R 4.3 (base engine, `stats`), `jsonlite`, `covr`, `lintr`; React 19, TypeScript, Vite 8, Playwright 1.63, vitest, axe-core. Licenses: `THIRD_PARTY_NOTICES.md`.

## Roadmap

- Count-level suppression rules and more age bands.
- Design-based variance when the published tables carry it.
- Browser-side engine through webR once its runtime can be tested in CI.

## Contributing

See `CONTRIBUTING.md` and `CODE_OF_CONDUCT.md`. Vulnerability reports: `SECURITY.md`.

## License

MIT, see `LICENSE`. NHANES data are U.S. government public-domain data. Changes: `CHANGELOG.md` (older notes in `NEWS.md`).
