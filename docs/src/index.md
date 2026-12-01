# AlgoDAG.jl

A Julia package for competitive programming workflows: define a DAG of alternative implementations of each step, verify they agree on sample input, benchmark every edge, pick the fastest path with dynamic programming, persist the plan, and execute it with zero runtime overhead.

## How it works

- A node is a `(logical quantity, data representation)` pair. Keeping `:vecs` and `:sorted_vecs` separate preserves optimal substructure for the DP.
- `ChoiceDAG` and `add_edge!` build the graph; edge ids are unique because saved plans refer to them by name.
- `tune!` verifies alternatives, times edges with Chairmarks, solves the DAG shortest path, and writes a TOML plan.
- `CompiledPlan` unrolls the saved function tuple with `Base.tail`, so a `const`-bound plan compiles down to direct composition.

See the [Examples](example.md) overview for four worked examples, starting with the Advent of Code Day 1 setup.

## What the API provides

- A small declarative graph API with unique edge ids and an acyclic invariant (`ChoiceDAG`, `add_edge!`).
- Verification on supplied inputs before any timing, with errors that name the offending edge.
- A structured `TuneResult` plus a human-readable bottleneck table from `show`.
- Saved plans reloaded into a concrete `CompiledPlan` that executes without dispatch or allocation overhead.
- Per-edge time and memory metrics with Pareto choices; the fastest path is the default.
- A documented semantic-equivalence relation, so "same value" is a guarantee rather than an assumption.

The stories behind these features are on [Use cases](usecases.md); the equality contract is on [Guarantees](guarantees.md).

## Time vs memory

Every edge records `.time`, `.allocs` and `.bytes` from Chairmarks. `tune!` computes a Pareto frontier over `(time, bytes)` across all reachable paths and stores it in the plan TOML alongside the edge metrics. The default selection is the fastest path; `best_plan(res; criterion=:memory)` picks the lowest-allocation option and `criterion=:pareto` lists all options.

```julia
res = tune!(dag, :part1, lines)
res.pareto              # non-dominated (path, time, bytes) options
best_plan(res)          # fastest (default)
best_plan(res; criterion=:memory)
```

## Quick start

```bash
julia --project -e 'using Pkg; Pkg.instantiate()'
julia --project -e 'using Pkg; Pkg.test()'
julia --project examples/day00/day00.jl --tune
julia --project examples/day00/day00.jl
```
