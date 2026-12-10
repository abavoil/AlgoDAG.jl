# Mixed precision

> **User story:** As a numerical-programming user, I want Float32 and Float64 kernels that agree within rounding to be accepted as the same result while warning me when the types differ, so that I can choose the best time/memory trade-off without silently changing dispatch and allocations. (See [Use cases on Home](@ref "Use cases").)

The [`examples/mixed_precision/mixed_precision.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/mixed_precision/mixed_precision.jl) example scores deterministic `(x, y)` pairs with six kernels: `score_naive`, `score_pairwise` and `score_kahan` in both Float32 and Float64, reached through `cast32`/`cast64` edges.

## Tolerance-based verification

- The reference is Float64 Kahan on a small test set. All six kernels are accepted with `rtol = 1e-5`, `atol = 1e-6`: values that differ only by rounding are semantically equal, even when their concrete element types differ.
- `type_warning = :warn` still names every edge whose value matches but whose type drifts (Float32 vs. Float64). The values are right, but downstream dispatch and allocations can change — this flag makes that visible instead of failing the run.

## Time vs memory

- Every edge records `.time`, `.allocs` and `.bytes` from Chairmarks. The tuner prints a bottleneck table (seconds, % of total, allocations, bytes), the winning path and the Pareto frontier as `(path, seconds, bytes)`; each Pareto option also carries `.allocs`, which the bottleneck table shows.
- `best_plan(res; criterion = :memory)` picks the lowest-byte option, `criterion = :allocations` the one with fewest allocations; the winning path (fastest, with near-ties resolved by `time_tol`) is the default.
- The winning plan is saved to `examples/mixed_precision/plans/mixed_precision.toml`, reloaded with `load_plan` and checked against the same reference.

## Run it from the repository root

```bash
julia --project=. examples/mixed_precision/mixed_precision.jl
make mixed-precision
```

The plan lives in `examples/mixed_precision/plans/`; the script resolves it from `@__DIR__`. See [Guarantees](guarantees.md) for the exact equality contract.
