# AlgoDAG.jl

A Julia package for turning a DAG of alternative implementations into a verified, benchmarked, zero-overhead execution plan. It was built for Advent of Code-style problems where an LLM or a human can write several candidate solutions per step, then let the machine decide which combination is fastest.

Documentation: <https://abavoil.github.io/AlgoDAG.jl/dev/>

## What it does

- Defines nodes by `(value, representation)` and edges as alternative implementations of one transition.
- Verifies that all alternatives reaching a node agree on a test input before benchmarking anything.
- Times every edge with Chairmarks, recording time, allocations and bytes.
- Picks the fastest path by dynamic programming, and also reports a time/memory Pareto frontier.
- Saves the winner to a TOML plan and reloads it as a concrete tuple of functions that executes with no dispatch or allocation overhead.

## Install and run

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. example1/example1.jl
```

`example1` is the full showcase: a slow beginner solution, then a 17-edge DAG with hand-written sorting and counting alternatives. It ends with the tuned answers, the winning paths, the bottleneck tables and a before/after speedup report. A mixed-precision numerical example and a self-tuning example live in `examples/`.

## Repository layout

- `src/` — package module, graph API, equivalence, tuning, compiled plans
- `example1/`, `examples/` — runnable showcases
- `docs/` — DocumenterVitepress source; `docs/src/example.md` has measured results
- `ROADMAP.md` — prioritization history and design decisions
- `AGENTS.md`, `CONTRIBUTING.md` — instructions for coding agents and contributors

## Workflow

Work is tracked in GitHub Issues and Draft PRs, not by editing `ROADMAP.md`. See [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.
