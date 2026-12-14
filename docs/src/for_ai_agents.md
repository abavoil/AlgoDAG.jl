# For AI agents

Minimal path from candidate implementations to a verified, zero-overhead plan. Always run Julia with `--project`. `tune_dag!` is exported and safe unqualified alongside BenchmarkTools; other calls are qualified (`AlgoDAG.add_edge!`, `AlgoDAG.best_plan`, `AlgoDAG.load_plan`) because a user `startup.jl` can make the bare names ambiguous. The old `AlgoDAG.tune!` is a deprecated alias.

```julia
using AlgoDAG

real = ["1", "2", "3"]   # real input
test = ["1", "2", "3"]   # sample input for verification

# 1. Two alternative implementations of the same step (must agree on test_input)
parse_split(lines) = [parse(Int, first(split(l))) for l in lines]
parse_loop(lines)  = [parse(Int, l) for l in lines]
answer(v) = sum(v)

# 2. Build the DAG; node names carry representation
dag = ChoiceDAG(:lines)
AlgoDAG.add_edge!(dag, :parse_split, :lines, :ints,   parse_split)
AlgoDAG.add_edge!(dag, :parse_loop,  :lines, :ints,   parse_loop)
AlgoDAG.add_edge!(dag, :answer,      :ints,  :result, answer)

# 3. Verify on test_input, benchmark on real input, save the winning plan
res = tune_dag!(dag, :result, real;
            plan_path = joinpath(@__DIR__, "plans", "answer.toml"),
            test_input = test, expected_test = 6)
AlgoDAG.best_plan(res)   # winning edge ids (near-ties resolved by `time_tol`)

# 4. Load once into a const; execute with zero overhead
const PLAN = AlgoDAG.load_plan(dag, joinpath(@__DIR__, "plans", "answer.toml"))
PLAN(real)       # 6
```

Tune once to write the TOML; later runs skip `tune_dag!` and just `AlgoDAG.load_plan` the saved file.

## Rules (non-negotiable)

- **Unique edge ids** — plans serialize by id; `add_edge!` rejects duplicates.
- **Acyclic DAG** — `tune_dag!` throws on cycles; check with `is_acyclic`.
- **Reachability** — only nodes reachable from `start` that can also reach `target` are verified and tuned.
- **Semantic equality** — alternatives at a node must agree on `test_input` (`semantic_equal`: `1 == 1.0 == 1//1`, floats by `rtol`/`atol`, `Bool` ≠ number). Verification errors name the edge, both values and types.
- **`mutates=true`** — fresh `deepcopy` per eval; keep the flag accurate.
- **Representation** — keep `:pairs` and `:sorted` at separate nodes; collapsing them breaks DP optimal substructure.
- **Zero dispatch** — a concrete `CompiledPlan{Tuple}` unrolled via `Base.tail`, bound to a `const`; never loop over `Vector{Function}`. Mutating edges pay one deepcopy.
- **`--project`** — always run `julia --project ...` so the right environment is used.

## API at a glance

```text
NodeId = Symbol; EdgeId = Symbol
    Node and edge identifier types.

struct ChoiceEdge
    Fields: id::EdgeId, src::NodeId, dst::NodeId, fn::Function, mutates::Bool
    Set mutates=true when fn changes its input in place.

mutable struct ChoiceDAG; ChoiceDAG(start::NodeId)
    Mutable container; `start` is the source node.

add_edge!(dag, id::EdgeId, src::NodeId, dst::NodeId, fn::Function;
          mutates::Bool=false) -> dag
    Adds an alternative edge; rejects duplicate ids.

is_acyclic(dag)::Bool
    True when the DAG has no cycles (backs Graphs.is_cyclic).

measure_edge(fn::F, x::X; mutates::Bool, seconds::Float64) where {F,X}
    NamedTuple (time, allocs, bytes); time in seconds. Use this type barrier.

tune_dag!(dag, target::NodeId, real_input;
      plan_path=nothing, test_input=nothing, expected_test=nothing,
      seconds_per_edge=0.05, verify_all_edges=true,
      equivalent=semantic_equal, rtol=1e-8, atol=1e-10,
      type_warning=:warn, max_pareto=32, time_tol=0.01)::TuneResult
    Verifies on test_input, times edges, solves the shortest path, computes the
    time/bytes/allocations Pareto frontier, and optionally writes a TOML plan.
    Near-ties within `time_tol` are resolved by bytes, allocations, step count,
    then edge ids.

semantic_equal(a, b; rtol=1e-8, atol=1e-10) -> Bool
    Semantic equality: equal numeric values agree across types, floats use
    rtol/atol, containers compare recursively, Bool != number, NaN == NaN,
    missing == missing. Default relation for tune_dag! verification.

struct ParetoOption
    path::Vector{EdgeId}; time::Float64; bytes::Int; allocs::Int
    A non-dominated (time, bytes, allocs) plan kept in TuneResult.pareto.

struct TuneResult
    path::Vector{EdgeId}; estimated_time::Float64
    timings::Dict{EdgeId,Float64}; allocations::Dict{EdgeId,Int}
    bytes::Dict{EdgeId,Int}; pareto::Vector{ParetoOption}; target::NodeId
    plan_path::Union{Nothing,String}
Base.show(io, ::MIME"text/plain", res::TuneResult)
    Bottleneck table sorted by percent of total time, with allocs/bytes.

compile_plan(dag, ids::AbstractVector{EdgeId})::CompiledPlan
struct CompiledPlan{F<:Tuple}
    Callable; zero overhead when bound to a const. mutates=true edges get a
    deepcopy barrier.

load_plan(dag, plan_path::AbstractString)::CompiledPlan
    Reads a saved TOML plan and validates the edge chain.

best_plan(result::TuneResult; criterion::Symbol=:time)
    Criteria: :time (default), :memory (lowest bytes) and :allocations
    (fewest allocations) -> Vector{EdgeId}; :pareto -> Vector{Vector{EdgeId}}.

to_mermaid(dag, res)::String
    Mermaid `flowchart LR` of the DAG; edges labelled with time/bytes/allocs,
    thick arrows (`==>`) on the winning path.

report_markdown(res, beginner; dag)::String
    Markdown table comparing a beginner `(; time, allocs, bytes)` to the tuned
    path, plus winning edges and the Mermaid flowchart.
```

## Modeling rules

1. Name nodes by (value, representation), e.g. `:vecs` vs `:sorted_vecs`;
   collapsing representations destroys DP optimal substructure.
2. Pass `mutates=true` for in-place functions; `measure_edge` puts the `deepcopy` inside the measured expression and uses adaptive evals.
3. Avoid `mutates=true` on sub-30 microsecond steps when a pure version exists.

## Reading results

- `res.path`: winning EdgeIds in order; `res.estimated_time`: summed edge time.
- Plain-text `show`: edges sorted by share of total time (top = bottleneck),
  with allocations and bytes per edge.
- Saved TOML: `[edge_timings]`, `[edge_allocations]`, `[edge_bytes]` keyed by
  EdgeId, plus a `pareto` array with total time, bytes and allocations.
- `best_plan(res; criterion=:memory)` / `:allocations` / `:pareto` re-read the same numbers.
- Gates: `Pkg.test()`, `Aqua.test_all(AlgoDAG)`, `JET.@test_opt` on the plan.

Full signatures are on [API](api.md); the equality contract is on [Guarantees](guarantees.md).
