# AlgoDAG.jl — dependency & performance notes

Notes for the implementer. The user-supplied implementation guide is the source
of truth for the design; `ROADMAP.md` is the work plan.

## Chairmarks (benchmarking)

This package uses **Chairmarks**, not BenchmarkTools. Do not copy BenchmarkTools
patterns (`@benchmark`, `setup=`, `samples=`) into this codebase.

- `Chairmarks.@b expr` returns a `Chairmarks.Sample`.
- Relevant fields: `.time` (seconds — the minimum observed time), `.allocs`,
  `.bytes`, `.evals`.
- Pipeline syntax uses a setup expression with `_` as its result:

  ```julia
  s = @b deepcopy(x) fn(_) evals=1 seconds=budget
  ```

  Here `deepcopy(x)` is the per-evaluation setup, `_` is that value, and
  `fn(_)` is what gets timed. Use this for `mutates=true` edges so every
  evaluation starts from a fresh copy instead of already-processed data.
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

## Verification gates

- `julia --project -e 'using Pkg; Pkg.test()'`
- `Aqua.test_all(AlgoDAG)`
- `JET.@test_opt` on a call to a loaded `CompiledPlan` (prove zero overhead).
