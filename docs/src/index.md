# AlgoDAG.jl

A Julia package for competitive programming workflows: define a DAG of alternative implementations of each step, verify they agree on sample input when `test_input` is supplied (the default `nothing` skips verification), benchmark every edge, pick the fastest path with dynamic programming, persist the plan, and execute it with zero runtime overhead.

## How it works

- A node is a `(logical quantity, data representation)` pair. Keeping `:pairs` and `:sorted` separate preserves optimal substructure for the DP.
- `ChoiceDAG` and `add_edge!` build the graph; edge ids are unique because saved plans refer to them by name.
- `tune_dag!` verifies alternatives when `test_input` is supplied (the default `nothing` skips verification), times edges with Chairmarks, solves the DAG shortest path, and writes a TOML plan when `plan_path` is given.
- `CompiledPlan` unrolls the saved function tuple with `Base.tail`, so a `const`-bound plan compiles down to direct composition.

See the [Examples](example.md) overview for the three worked examples; the `day00` walkthrough is folded into the Advent of Code page, so the `examples/` folder has four entries.

## Use cases

### Advent of Code with an LLM

[Advent of Code example](example_aoc.md)

"As a competitive programmer or LLM agent, I want to write several candidate implementations per step, have the machine prove they agree on the sample, then pick and persist the fastest — so that I can trust the answer and reuse the winner tomorrow without re-tuning."

### Mixed-precision numerical pipeline

[Mixed precision example](example_mixed_precision.md)

"As a numerical programmer, I want Float32 and Float64 kernels that agree within rounding to count as the same result, while warning me when the types differ — so that I can choose the best time/memory trade-off without silently changing dispatch."

### Self tuning of AlgoDAG.jl

[Self-tuning example](example_self_tuning.md)

"As a library maintainer, I want to re-tune my own hot helper on every release and bake the winner into the shipped code, so that I always run the fastest verified alternative."

## What the API provides

- A small declarative graph API with unique edge ids and an acyclic invariant (`ChoiceDAG`, `add_edge!`).
- Verification on supplied inputs before any timing, with errors that name the offending edge.
- A structured `TuneResult` plus a human-readable bottleneck table from `show`.
- Saved plans reloaded into a concrete `CompiledPlan` that executes with zero dispatch; mutating edges pay one deepcopy.
- Per-edge time and memory metrics with Pareto choices; the winning path (fastest, with near-ties resolved by `time_tol`) is the default.
- A documented semantic-equivalence relation, so "same value" is a guarantee rather than an assumption.

The equality contract is on [Guarantees](guarantees.md).

## Time vs memory

Every edge records `.time`, `.allocs` and `.bytes` from Chairmarks. `tune_dag!` computes a Pareto frontier over `(time, bytes, allocs)` across all reachable paths and stores it in the plan TOML alongside the edge metrics. The default selection is the winning path, with near-ties resolved by `time_tol`; `best_plan(res; criterion=:memory)` picks the lowest-byte option, `criterion=:allocations` the one with fewest allocations, and `criterion=:pareto` lists all options.

Exactly equal measured times are broken by bytes, then allocations, then EdgeId in the Pareto ordering; the default plan resolves near-ties by bytes, allocations, step count then ids within `time_tol`. `res.pareto` still reports exact-time order — pin a plan if a boundary-sensitive choice must stay fixed.

```julia
res = tune_dag!(dag, :part1, lines)
res.pareto              # non-dominated (path, time, bytes, allocs) options
best_plan(res)          # winning path (default)
best_plan(res; criterion=:memory)
best_plan(res; criterion=:allocations)
```

## Quick start

```bash
julia --project -e 'using Pkg; Pkg.instantiate()'
julia --project -e 'using Pkg; Pkg.test()'
julia --project examples/day00/day00.jl --tune
julia --project examples/day00/day00.jl
```
