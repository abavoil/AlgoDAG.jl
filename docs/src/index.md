# AlgoDAG.jl

A Julia package for competitive programming workflows: define a DAG of alternative implementations of each step, verify they agree on sample input, benchmark every edge, pick the fastest path with dynamic programming, persist the plan, and execute it with zero runtime overhead.

## How it works

- A node is a `(logical quantity, data representation)` pair. Keeping `:vecs` and `:sorted_vecs` separate preserves optimal substructure for the DP.
- `ChoiceDAG` and `add_edge!` build the graph; edge ids are unique because saved plans refer to them by name.
- `tune!` verifies alternatives, times edges with Chairmarks, solves the DAG shortest path, and writes a TOML plan.
- `CompiledPlan` unrolls the saved function tuple with `Base.tail`, so a `const`-bound plan compiles down to direct composition.

See the [Example](example.md) tab for a complete Advent of Code Day 1 setup.

## Quick start

```bash
julia --project -e 'using Pkg; Pkg.instantiate()'
julia --project -e 'using Pkg; Pkg.test()'
julia --project examples/day00.jl --tune
julia --project examples/day00.jl
```
