# Contributing

CohortShift accepts bug reports and small changes that keep the aggregate-only boundary. Individual records, imputed outcomes, causal adjustment, and treatment recommendations stay out of scope.

1. Install R 4.3 or newer (the engine needs no extra packages; dev tasks need `jsonlite`, `covr`, `lintr`) and Node 22 for the demo.
2. From a checkout, run `make lint`, `make test` and, for demo changes, `make demo-build && make e2e`.
3. Run the demo in the README and compare `out/cohortshift/result.json` with `inst/fixtures/oracle/proof-case.md`.
4. Fictional fixtures are test vectors only; record them in `inst/fixtures/manifest.json`. Real data goes through `scripts/fetch_data.R` with a checksum.
5. Do not commit generated `out/` directories, credentials, or clinical records.

Open a pull request against `main`. The GitHub Actions workflow runs the tests and the fixture demo without secrets.
