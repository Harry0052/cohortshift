.PHONY: install fetch-data check-data lint test coverage build demo-data demo-build demo e2e screenshot check

install: ## Node dependencies for the demo (R dev tasks need jsonlite, covr, lintr)
	cd demo && npm ci

fetch-data: ## Re-download NHANES, verify its SHA-256 and regenerate the aggregate tables
	Rscript scripts/fetch_data.R

check-data: ## Verify the committed aggregate tables against the manifest
	Rscript scripts/fetch_data.R --check

lint:
	Rscript scripts/lint.R
	cd demo && npm run typecheck

test:
	Rscript tests/test-all.R
	cd demo && npm test

coverage:
	Rscript scripts/coverage.R

build: ## Build the R package tarball
	R CMD build .

demo-data: ## Run the real R engine over the NHANES aggregates (about a minute)
	Rscript scripts/build_demo_data.R

demo-build: demo-data
	cd demo && npm ci && npm run build

demo: demo-build ## Build and serve the demo at http://127.0.0.1:$${DEMO_PORT:-4173}/
	cd demo && npm run preview

e2e:
	cd demo && npm run e2e -- --trace off

screenshot:
	cd demo && npm run screenshot

check: lint test coverage check-data
