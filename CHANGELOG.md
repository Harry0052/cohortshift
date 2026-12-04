# Changelog

## 0.2.0 - 2026-12-04

- Live demo on GitHub Pages: React and TypeScript app showing results the real R engine computed on NHANES 2009-2012 aggregate tables, with custom target mixes, joint tables withheld or published, chart, table, written analysis and CSV export.
- Real data: `scripts/fetch_data.R` downloads `NHANESraw.rda` (SHA-256 pinned) and writes 48 aggregate tables plus a manifest. No individual records are committed.
- Statistics: `marginal_inference()` adds Wilson intervals, Cohen's h and an exact binomial test to marginal gaps.
- Validation on real data: `scripts/validate_real.R` finds 96 of 96 exact joint counts inside the Fréchet bounds.
- Accessibility: axe checks and keyboard test in the end-to-end suite.
- Repo standards: CI (lint, tests, coverage, build, demo, e2e), deploy and release workflows, Dependabot, templates, Code of Conduct, pre-commit, THIRD_PARTY_NOTICES, docs (foundation, data sources, architecture).
- Internal build log moved to `docs/history/`.

## 0.1.0

First working release. See `NEWS.md`.
