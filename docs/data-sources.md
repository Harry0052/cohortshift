# Data sources

## NHANES 2009-2010 and 2011-2012 (real data)

| Item | Value |
| --- | --- |
| Publisher | National Center for Health Statistics, CDC (National Health and Nutrition Examination Survey) |
| License | U.S. government work, public domain. The R package that redistributes the file is GPL (>= 2); this repository commits only derived counts |
| Distribution used | R object `NHANESraw` from the NHANES R package: `https://raw.githubusercontent.com/ProjectMOSAIC/NHANES/master/data/NHANESraw.rda` |
| SHA-256 (verified) | `f93a21ad0e492f5bc492ac5b96ac81cdb9171b190ac149981f6ce8f9ebdea2e4` |
| Size | 908570 bytes, 20293 participant rows, 79 columns |
| Canonical source | https://www.cdc.gov/nchs/nhanes/index.html (SAS transport files; blocked in the build environment, and not byte-identical to the R object, so the pinned mirror is the verified path) |
| Attribution | Data: NHANES, National Center for Health Statistics, CDC. Not endorsed by CDC. |

The raw file has one row per participant. It is downloaded to `data/raw/` (git-ignored) by `scripts/fetch_data.R`, checked against the SHA-256 above, and reduced to counts. **No individual-level record is committed.** What is committed is `inst/extdata/nhanes/` (48 CSV files, about 208 KB) and `manifest.json` with each file's SHA-256 (`Rscript scripts/fetch_data.R --check`).

### How the tables are built

* Adults: age 18 or older, with a complete measurement for the severity definition.
* Study side: unweighted counts of examined participants. This stands in for an enrolled study cohort. It is not a published trial.
* Target side: survey-weighted persons, `WTMEC2YR / 2` summed over the two pooled cycles, rounded per cell so margins equal the sum of their cells.
* Age strata: `under_65` (18 to 64) and `age_65_plus`, the exact buckets the engine supports.
* Severity definitions (the engine's `severity.binary.v1` and `v2` ids):
  * `hypertension2`: mean systolic >= 140 or mean diastolic >= 90 mmHg (2017 ACC/AHA stage 2 threshold). A measurement, not a diagnosis.
  * `obesity2`: measured BMI >= 35 kg/m2 (WHO class II threshold).
* Populations: all adults, women, men, Black, Hispanic (NHANES `Hispanic` plus `Mexican`), White. Both roles exist for every population, so any study can be compared with any target.

| Measure | Population | Study n (unweighted) | Target n (weighted persons) |
| --- | --- | --- | --- |
| hypertension2 | all adults | 11424 | 219704256 |
| hypertension2 | Black / Hispanic / White | 2537 / 2840 / 4828 | 25248233 / 30937789 / 147600392 |
| obesity2 | all adults | 11811 | 226785291 |
| obesity2 | Black / Hispanic / White | 2636 / 2943 / 4941 | 26336289 / 32168821 / 151316778 |

### Limits

* NHANES oversamples some groups, so the unweighted study side is not a probability sample of the target. That oversampling is the gap the demo shows.
* The interval on a marginal gap treats the study as a simple random sample and the target share as known. Survey design effects are not modelled.
* "Simulated" content: none. Custom target mixes in the demo are user-declared shares (labelled "Custom target mix") run through the real engine; they are not claims about any population.

## Fictional fixtures

`inst/fixtures/` holds the original hand-made fictional tables. They exist only as unit-test vectors with hand-derived oracle values (`inst/fixtures/oracle/`), and are not shown in the demo as data.
