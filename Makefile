.PHONY: test fmt docs example1 mixed-precision self-tuning-example examples self-tune check release

VERSION ?= 0.3.0

test:
	julia --project=. -e 'using Pkg; Pkg.test()'

fmt:
	julia -e 'using Pkg; Pkg.activate(; temp=true); Pkg.add("JuliaFormatter"); using JuliaFormatter; format(["src", "test", "examples", "example1", "scripts", "docs/make.jl"]; overwrite=true)'

docs:
	julia --project=docs docs/make.jl

example1:
	julia --project=. example1/example1.jl

mixed-precision:
	julia --project=. examples/mixed_precision.jl

self-tuning-example:
	julia --project=. examples/self_tuning.jl

examples: example1 mixed-precision self-tuning-example

self-tune:
	julia --project=. scripts/self_tune.jl

check: test docs examples self-tune

# Runs every gate, re-applies AlgoDAG to itself, then tags and publishes the release.
release: check
	bash scripts/release.sh $(VERSION)
