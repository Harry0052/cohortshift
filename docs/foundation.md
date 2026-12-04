# Foundation research

Searched on 2026-12-03 (GitHub search API for stars, pushed date and license; package metadata for the rest). The rule: build on mature open-source parts, keep the statistical core small and exact.

| Need | Chosen | Why | Rejected | Why not |
| --- | --- | --- | --- | --- |
| Engine language | Base R (the existing engine) | Integer arithmetic on counts is exact; no dependency drift; runs anywhere R 4.3 runs | tidyverse (dplyr 5090 stars, ggplot2 7032, pushed 2026-11/12) | Excellent, but the engine is a handful of pure functions on small tables. A dependency tree would not make Fréchet bounds more exact. |
| Inference | `stats` (`binom.test`, `qnorm`) | Ships with R, no new dependency | `survey` (CRAN mirror only, 28 stars) | Would be right for design-based variance, but needs record-level strata and PSUs. The product is aggregate-only by design; the limitation is documented instead. |
| R tests and coverage | Existing check harness + `covr` 3.6.4 (MIT) | The harness already encodes the hand-derived oracle; covr gives line coverage | testthat (945 stars) | Migrating 100 working checks buys nothing for the demo. Kept as a future option. |
| R lint | `lintr` 3.1.1 (MIT, 1302 stars, pushed 2026-12-02) | Standard R linter, runs in pre-commit and CI | styler | Formatting only. |
| JSON for data scripts | `jsonlite` 1.8.8 (MIT, 404 stars) | Reads and writes the manifest and demo data | hand-rolled writer | The engine keeps its own tiny writer for the CLI so it needs no packages. |
| Browser demo | React 19 + TypeScript + Vite 8 (MIT) consuming JSON produced by the R engine | Accessible, typed state, component tests, tested here | webR (1105 stars), Shinylive (235) | Their CDNs are not reachable from the build environment, so the browser runtime could not be tested here; results are precomputed by the real engine at build time instead. Shiny (5709): needs a server. |
| Accessibility check | `@axe-core/playwright` (MPL-2.0) | Runs inside the end-to-end tests | manual only | Not repeatable. |
| E2E | Playwright 1.63.0 (Apache-2.0) | Already pinned by the environment | | |

Data foundation: see `docs/data-sources.md`. The aggregate NHANES tables are the "published" tables the engine compares; the existing fictional fixtures stay as unit-test vectors only.
