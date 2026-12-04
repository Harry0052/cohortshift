# Architecture

```mermaid
flowchart LR
  raw[(NHANESraw.rda<br/>pinned SHA-256)] --> fetch[scripts/fetch_data.R]
  fetch --> agg[inst/extdata/nhanes<br/>aggregate CSV + manifest]
  agg --> engine
  subgraph engine[R engine: R/]
    schema[schema.R, bins.R<br/>validation, bin harmonisation] --> compare[compare.R, bounds.R<br/>shares, Frechet bounds, evidence labels]
    compare --> stats[stats.R<br/>Wilson CI, Cohen's h, exact test]
    compare --> report[report.R, json.R<br/>HTML, JSON, text export]
  end
  engine --> cli[bin/cohortshift.R CLI]
  engine --> build[scripts/build_demo_data.R]
  build --> json[demo/public/data/cohortshift.json]
  json --> ui[React + TypeScript demo]
  ui --> pages[GitHub Pages]
```

* **Validation first.** `schema.R` and `bins.R` reject row-level data, overlapping age bands, unequal severity definitions and joints that do not reproduce a declared margin, before any arithmetic.
* **Descriptive calculations** (`margins.R`, `bounds.R`, `compare.R`) are pure functions on validated tables. An intersection is *identified* (exact joint), *bounded* (Fréchet range from the margins) or unavailable; observed zero, suppressed, absent and unevaluable cells stay distinct.
* **Inference** (`stats.R`) is separate and optional.
* **Export** (`report.R`) writes `result.json`, `summary.txt` and `report.html`.
* **Demo**: `scripts/build_demo_data.R` runs the engine over every study, target and joint-mode combination (144 comparisons) plus an 11 x 11 grid of custom target mixes per study, definition and joint mode. The page only displays and exports these results.
* **CI/CD**: `ci.yml` on every push; `deploy-demo.yml` on `main` publishes `demo/dist` to `gh-pages` and a smoke job runs the e2e tests against the live URL; `release.yml` runs on `v*.*.*` tags.
