# AlgoDAG.jl

A Julia package for turning a DAG of alternative implementations into a verified, benchmarked, zero-overhead execution plan. It was built for Advent of Code-style problems where an LLM or a human can write several candidate solutions per step, then let the machine decide which combination is fastest.

[![CI](https://github.com/abavoil/AlgoDAG.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/abavoil/AlgoDAG.jl/actions/workflows/CI.yml)
[![docs](https://img.shields.io/badge/docs-latest-blue.svg)](https://abavoil.github.io/AlgoDAG.jl/)

## What it does

- Defines nodes by `(value, representation)` and edges as alternative implementations of one transition.
- Verifies that all alternatives reaching a node agree on `test_input` before benchmarking anything (pass `test_input`; the default `nothing` skips verification).
- Times every edge with Chairmarks, recording time, allocations and bytes.
- Picks the fastest path by dynamic programming, and also reports a time/memory Pareto frontier.
- Saves the winner to a TOML plan and reloads it as a concrete tuple of functions that executes with zero dispatch; mutating edges pay one deepcopy.

## Install and run

Requires Julia 1.10 or newer.

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. examples/example_aoc/example_aoc.jl
```

`examples/example_aoc` is the full showcase: a slow beginner solution, then a 17-edge DAG with hand-written sorting and counting alternatives. It ends with the tuned answers, the winning paths, the bottleneck tables and a before/after speedup report. The mixed-precision, self-tuning and `examples/day00/` examples each live in their own folder under `examples/`; see [examples/README.md](examples/README.md).

## Repository layout

- `src/` — package module, graph API, equivalence, tuning, compiled plans
- `examples/` — self-contained runnable showcases, one folder per example (see [examples/README.md](examples/README.md))
- `docs/` — DocumenterVitepress source; one page per example, starting at `docs/src/example.md`
- `ROADMAP.md` — prioritization history and design decisions
- `AGENTS.md`, `CONTRIBUTING.md` — instructions for coding agents and contributors

## Workflow

See [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
