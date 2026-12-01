# AlgoDAG.jl

Julia package for competitive programming (AoC-style): define a DAG of alternative implementations, verify they agree, benchmark each edge, pick the fastest path with DP, persist it, and execute it with zero runtime overhead.

`ROADMAP.md` is the build plan. Source of truth for design: the implementation guide the user supplied (state-aware nodes, function barriers, `CompiledPlan`).

## Repo

- Working tree: `/Users/abavoil/git/AlgoDAG.jl`, branch `main`. Private remote `origin` → `https://github.com/abavoil/AlgoDAG.jl`.

## Architecture

- **State-aware nodes**: a node is `(logical_quantity, data_representation)`, not just a value. Keep `:vecs` (unsorted) and `:sorted_vecs` (sorted) as *separate* nodes — collapsing them breaks DP optimal substructure and prevents downstream zero-allocation edges (e.g. two-pointer part 2).
- **Layout**: `src/AlgoDAG.jl` (exports), `src/graph.jl` (Node/Edge/`ChoiceDAG` + `add_edge!`), `src/tune.jl` (verify, time, DP, TOML save), `src/compile.jl` (`CompiledPlan` load/execute), `test/runtests.jl`, `examples/day00.jl`, `plans/`, `data/`.
- **Deps**: Chairmarks, Graphs, Preferences (optional), TOML + Test (stdlib). Manage with `Pkg`, never hand-edit manifests.

## Commands

- Setup: `julia --project -e 'using Pkg; Pkg.instantiate()'`
- Tests: `julia --project -e 'using Pkg; Pkg.test()'`
- Tune then run: `julia --project examples/day00.jl --tune` (writes `plans/day00_part{1,2}.toml`), then `julia --project examples/day00.jl`
- Docs: `julia --project=docs docs/make.jl` → `docs/build/1` (DocumenterVitepress; npm handled automatically).
- All gates + self-tuning: `make check`. Release: `make release VERSION=0.3.0` (tests, docs, example1, self-tune, then tag + publish).
- Always run with `--project`.

## Script gotcha

- A user `startup.jl` that loads BenchmarkTools/Graphs makes `tune!` and `add_edge!` ambiguous in standalone scripts. Qualify them as `AlgoDAG.tune!` / `AlgoDAG.add_edge!` (see `examples/` and `scripts/`).

## Tooling gotchas

- Julia 1.13 stores path deps in a `[sources]` section, not as a `{path=...}` table inside `[deps]` — the latter fails with a UUID conversion error (`docs/Project.toml` uses `[sources]`).
- `Aqua`, `JET`, `JuliaFormatter` and `Test` are test-only extras, so a plain `julia --project` cannot `using JuliaFormatter`; activate a temp env or `Pkg.add("JuliaFormatter")` before formatting.
- Registry prior art for autotuning/equality is recorded in `DEPS_NOTES.md` (`LinearSolveAutotune`, `IsApprox`, `StructEquality`) — check it before adding overlapping features.

## Non-obvious rules (easy to get wrong)

- **Benchmark through a function barrier.** `ChoiceEdge.fn` is an abstract `Function`; calling it directly in a generic loop adds dynamic dispatch to the timing. Use `measure_edge(fn::F, x::X; ...) where {F,X}`. `Chairmarks.@b` `.time` is the minimum observed time in seconds.
- **`mutates=true` edges**: `deepcopy` the input before every eval and use `evals=1`, or you benchmark already-processed data. Sub-30µs mutating edges are noisy — prefer non-mutating edges, but keep the `mutates` flag accurate and test it.
- **Zero overhead = concrete `CompiledPlan{Tuple}`** unrolled with `@inline _run_plan(Base.tail(funcs), first(funcs)(x))`, bound to a `const`. Never loop over `Vector{Function}` — that dispatches and allocates on every step.
- **Edge IDs must be unique** — plans serialize by `EdgeId`. Reject duplicates in `add_edge!`.
- **Acyclic invariant**: check `Graphs.is_cyclic`; when tuning one target, restrict to nodes reachable from `start` that can reach `target` so unrelated branches aren't measured.
- **Verification contract**: every alternative reaching the same node must produce *semantically equal* output on `test_input` — `1`, `1.0` and `1//1` are equal, floats use `rtol`/`atol`, containers are compared recursively; `Bool` vs number is not equal. On disagreement throw an error naming the offending edge id, both values and both types. Equal values with different concrete types only warn (`type_warning`), since they can change dispatch. Strict node-declared representation is deferred to the roadmap. Final plan must match manual composition with 0 extra allocations under `@b`.
- Day-1 data files (`data/day00*.txt`) are inputs, not generated — they must exist before tuning.
