# AlgoDAG.jl — dependency & performance notes

Notes for the implementer. `Project.toml`, `src/`, `docs/`, `scripts/` and the
test suite are the source of truth for current behaviour; GitHub Issues and
their native statuses track active work. `ROADMAP.md` is a
design/prioritization record, not the work plan.

## Chairmarks (benchmarking)

This package uses **Chairmarks**, not BenchmarkTools. Do not copy BenchmarkTools
patterns (`@benchmark`, `setup=`, `samples=`) into this codebase.

- `Chairmarks.@b expr` returns a `Chairmarks.Sample`.
- Relevant fields: `.time` (seconds — the minimum observed time), `.allocs`,
  `.bytes`, `.evals`.
- For `mutates=true`, put the copy inside the measured expression and let `@b`
  pick the evals budget:

  ```julia
  s = @b fn(deepcopy(x)) seconds=budget
  ```

  The first `@b` expression is untimed setup, so `deepcopy(x)` there would leave
  the copy out of `.time`, `.allocs` and `.bytes`. This form gives every
  evaluation a fresh copy and times it; adaptive evals keep fast edges from
  quantising to a zero-length sample.
- `@b` evaluates in the **calling local scope**. Calling it at global scope, or
  over an abstract `Function` field, adds global-scope/dynamic-dispatch cost to
  the very number being measured. Always time through a type-parameterized
  function barrier so `F` and `X` are concrete at the call site:

  ```julia
  function measure_edge(fn::F, x::X; mutates::Bool, seconds::Float64) where {F,X}
      # @b runs here, in this concrete local scope
  end
  ```
- Read the installed docs for the exact DSL: `@doc Chairmarks.@b` in the active
  environment (`julia --project`).

## Graphs.jl (DAG structure)

- `Graphs.SimpleDiGraph(n)` builds the adjacency structure from node indices.
- `Graphs.add_edge!(g, i, j)` adds a directed edge (kept distinct from the
  user-facing `AlgoDAG.add_edge!`).
- `Graphs.is_cyclic(g)` backs `is_acyclic(dag)`.
- `Graphs.topological_sort_by_dfs(g)` gives the order for the shortest-path DP;
  restrict it to the subgraph reachable from `start` that can also reach
  `target` so unrelated branches are not measured.

## TOML (stdlib, plan persistence)

- `TOML.print(io, dict)` writes a plan.
- `TOML.parsefile(path)` reads it back in `load_plan`.
- Layout: `[edge_timings]`, `[edge_allocations]`, `[edge_bytes]` keyed by
  `EdgeId`, plus a `pareto` array of options with total time and total bytes.

## Performance contract

1. `CompiledPlan` stores a **concrete `Tuple`** of functions and recurses with
   `@inline _run_plan(Base.tail(funcs), first(funcs)(x))`. Bind the plan to a
   `const`; never loop over `Vector{Function}` (that dispatches and allocates
   on every step).
2. Never call `edge.fn(x)` directly in a benchmarking loop — use the
   `measure_edge(fn::F, x::X) where {F,X}` barrier.
3. Reject before benchmarking: duplicate edge ids, cycles, targets unreachable
   from `start`, and any alternatives that disagree on `test_input` (the error
   must name the offending `EdgeId`).
4. Every exported symbol has a docstring with its signature and a 3-line
   runnable example.

## Opt-in edge diagnostics (`scripts/diagnose.jl`)

- `julia --project=. scripts/diagnose.jl <edge-id>` is a developer CLI. It is never imported by `AlgoDAG`, so it adds no `[deps]` entry and cannot affect runtime.
- It uses only stdlibs (`Profile`, `InteractiveUtils`) and `JET`, which is already a test-only extra. JET is loaded in a throwaway, offline `Pkg` env so `Project.toml` is never edited.
- Sub-millisecond edges are batched inside a type-stable `@noinline` barrier: `reps = clamp(round(Int, 0.15 / time), 1, 100_000)`. Harness frames (`_profile_edge_loop`, REPL/loader frames) are stripped from the flat profile. `Profile.Allocs` uses `sample_rate=1.0` for modest allocation counts.
- The compact digest is Candidate A from issue #4: a one-line `@edge` header anchored in Chairmarks `.time`/`.allocs`/`.bytes` from `TuneResult`, an `L` line breakdown, and an `H` hotspot table joining time% and bytes% with allocated type and file:line plus `[DYN]`/`[GC]`/`[PROMO]` tags.
- `format_digest(...)` lives in the import-free `scripts/digest.jl` and is covered by `test/runtests.jl`; profiling and JET never run during `tune!`.

## Verification gates

- `julia --project -e 'using Pkg; Pkg.test()'`
- `Aqua.test_all(AlgoDAG)`
- `JET.@test_opt` on a call to a loaded `CompiledPlan` (prove zero overhead).

## Registry prior art (checked 2026-12-02, Julia General)

- **`LinearSolveAutotune`** (registered, SciML, `LinearSolve.jl/lib/LinearSolveAutotune`) is the closest overlap: it benchmarks many linear solvers across problem sizes and element types, selects winners, stores choices in `Preferences`, returns a structured `AutotuneResults` (DataFrame + sysinfo) and plots results. It is domain-specific: no DAG of composed alternative steps, no per-node equivalence verification, no zero-overhead compiled plan, and no time/memory Pareto. Worth borrowing: Preferences-backed baked winners and the structured-results-plus-plot reporting pattern.
- **`IsApprox`** (registered) offers a general `AbstractApprox` interface (`Equal`, `Approx`, `EachApprox`, `UpToPhase`) for approximate predicates. More general than `semantic_equal` but matrix/predicate-oriented and an extra dependency. Keep our dependency-free recursive comparator for node verification; point users who need richer closeness notions to `IsApprox`.
- **`StructEquality`** (registered) generates `==`/`hash`/`isapprox` for custom structs — useful for user-defined node values, not a replacement for comparing across numeric types.
- Base `isapprox`/`≈` already covers scalars and arrays; the array method uses a norm, while our comparator is deliberately elementwise and also handles `Bool` vs number, NaN and `missing` explicitly.
- **`RuntimeGeneratedFunctions`**, **`FunctionWrappers`**, **`Unrolled`** (registered) solve runtime code generation, type erasure and macro unrolling. Our tuple + `Base.tail` execution needs none of them.
- **`GraphMakie`** is the heavy plotting option for the DAG-visualization TODO; **`Dagger`**/**`DagScheduler`** schedule DAG execution rather than choose among implementations; **`GraphMatFun`** optimizes computational graphs for matrix functions. Different problems.
- A registry code search for "autotune" and "algorithm selection" found only `LinearSolveAutotune`; no generic "benchmark DAG alternatives and pick the fastest path" or time/memory Pareto autotuner was found.
