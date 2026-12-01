.PHONY: test fmt docs day00 example1 mixed-precision self-tuning-example examples self-tune check release

VERSION ?= 0.3.0

test:
	julia --project=. -e 'using Pkg; Pkg.test()'

fmt:
	julia -e 'using Pkg; Pkg.activate(; temp=true); Pkg.add("JuliaFormatter"); using JuliaFormatter; format(["src", "test", "examples", "scripts", "docs/make.jl"]; overwrite=true)'

docs:
	julia --project=docs docs/make.jl

day00:
	julia --project=. examples/day00/day00.jl --tune

example1:
	julia --project=. examples/example1/example1.jl

mixed-precision:
	julia --project=. examples/mixed_precision/mixed_precision.jl

self-tuning-example:
	julia --project=. examples/self_tuning/self_tuning.jl

examples: day00 example1 mixed-precision self-tuning-example

self-tune:
	julia --project=. scripts/self_tune.jl

check: test docs examples self-tune

# Runs every gate, re-applies AlgoDAG to itself, then tags and publishes the release.
release: check
	bash scripts/release.sh $(VERSION)
