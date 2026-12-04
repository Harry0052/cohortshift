# CohortShift: agent notes

R package (base R engine) + CLI + React demo that displays results the engine precomputed.

## Commands
- Install demo deps: `make install` (R dev tasks need `jsonlite`, `covr`, `lintr`)
- Lint: `make lint` (lintr via `scripts/lint.R`, tsc)
- Tests: `Rscript tests/test-all.R`; component test `cd demo && npm test`; all: `make test`
- Coverage: `make coverage` (writes `coverage/coverage.txt`)
- Fetch/verify data: `make fetch-data`, `make check-data`
- Ground-truth validation: `Rscript scripts/validate_real.R`
- Build R tarball: `make build`
- Demo data + site: `make demo-build` (output `demo/dist`); serve: `make demo`
- E2E: `export DEMO_PORT=4211; make e2e`; override target with `BASE_URL=...`
- README screenshot: `make screenshot` (writes `docs/assets/demo.png`)
- CLI: `Rscript bin/cohortshift.R compare <study.csv> <target.csv> [--joints-study f] [--joints-target f] [--scenario f] [--out dir]`

## Conventions
- Engine files are listed in `bin/cohortshift.R`, `tests/test-all.R` and the scripts; add a new `R/*.R` file to all of them.
- Engine stays base R only; `jsonlite` is for scripts. Counts are exact integers; no interpolation of age bands.
- Real data only in product and demo. Fictional fixtures are unit-test vectors with hand-derived oracles.
- Never commit individual-level records; `data/raw/` and `demo/public/data/` are generated and git-ignored.
- `demo/public/data/cohortshift.json` is produced by `scripts/build_demo_data.R`; never edit by hand.
- Research software, not medical advice: no clinical claims, no treatment-effect language.
- Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`, `chore:`, `ci:`, `build:`).
- Workflows pin actions to commit SHAs; releases are cut by pushing a `v*.*.*` tag.
