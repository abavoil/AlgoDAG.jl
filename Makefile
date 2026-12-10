FMT_ENV := tmp/fmt-env
FMT_STAMP := $(FMT_ENV)/.refresh-stamp

.PHONY: test fmt-env fmt fmt-check docs day00 example_aoc mixed-precision self-tuning-example examples self-tune check release

test:
	julia --project=. -e 'using Pkg; Pkg.test()'

# Cached scratch env for JuliaFormatter. Project.toml mirrors CI's compat ("2").
# Refresh (which re-resolves the latest 2.x) at most once per day; the gate prints
# the resolved version on every run so any drift is visible. A refresh is a hard
# failure if it cannot complete — never continue with an unknown version.
fmt-env:
	@mkdir -p $(FMT_ENV)
	@printf 'name = "AlgoDAGFmtEnv"\nuuid = "00000000-0000-0000-0000-000000000077"\nversion = "0.1.0"\n\n[deps]\nJuliaFormatter = "98e50ef6-434e-11e9-1051-2b60c6c9e899"\n\n[compat]\nJuliaFormatter = "2"\n' > $(FMT_ENV)/Project.toml
	@today=$$(date +%F); \
	if [ -f $(FMT_STAMP) ] && [ -f $(FMT_ENV)/Manifest.toml ] && [ "$$(cat $(FMT_STAMP))" = "$$today" ]; then \
		echo "JuliaFormatter env: refresh already done today ($$today)"; \
	else \
		julia --project=$(FMT_ENV) -e 'using Pkg; Pkg.add("JuliaFormatter"); Pkg.update("JuliaFormatter")' || { echo "ERROR: could not prepare $(FMT_ENV) with JuliaFormatter; refusing to skip the formatter gate" >&2; exit 1; }; \
		printf '%s\n' "$$today" > $(FMT_STAMP) || { echo "ERROR: could not write $(FMT_STAMP)" >&2; exit 1; }; \
		echo "JuliaFormatter env: refreshed today ($$today)"; \
	fi

fmt: fmt-env
	julia --project=$(FMT_ENV) scripts/check_format.jl --fix

# Tracked Julia files only, read-only; names files on failure.
fmt-check: fmt-env
	julia --project=$(FMT_ENV) scripts/check_format.jl

docs:
	julia --project=docs -e 'using Pkg; Pkg.instantiate()'
	julia --project=docs docs/make.jl

day00:
	julia --project=. examples/day00/day00.jl --tune

example_aoc:
	julia --project=. examples/example_aoc/example_aoc.jl

mixed-precision:
	julia --project=. examples/mixed_precision/mixed_precision.jl

self-tuning-example:
	julia --project=. examples/self_tuning/self_tuning.jl

examples: day00 example_aoc mixed-precision self-tuning-example

self-tune:
	julia --project=. scripts/self_tune.jl

check: test docs examples self-tune fmt-check

# Runs every gate, re-applies AlgoDAG to itself, then tags and publishes the release.
# No default version: a stale one would downgrade Project.toml before tagging.
release: check
	bash scripts/release.sh $(if $(strip $(VERSION)),$(VERSION),$(error VERSION is required: make release VERSION=x.y.z))
