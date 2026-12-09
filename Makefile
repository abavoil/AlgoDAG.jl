.PHONY: test fmt docs day00 example_aoc mixed-precision self-tuning-example examples self-tune check release

test:
	julia --project=. -e 'using Pkg; Pkg.test()'

fmt:
	julia -e 'using Pkg; Pkg.activate(; temp=true); Pkg.add("JuliaFormatter"); using JuliaFormatter; format(["src", "test", "examples", "scripts", "docs/make.jl"]; overwrite=true)'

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

check: test docs examples self-tune

# Runs every gate, re-applies AlgoDAG to itself, then tags and publishes the release.
# No default version: a stale one would downgrade Project.toml before tagging.
release: check
	bash scripts/release.sh $(if $(strip $(VERSION)),$(VERSION),$(error VERSION is required: make release VERSION=x.y.z))
