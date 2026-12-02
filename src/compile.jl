"""    struct CompiledPlan{F<:Tuple}

A concrete tuple of functions unrolled at call time. Bind it to a `const` for zero dispatch, zero allocation execution.
"""
struct CompiledPlan{F<:Tuple}
    funcs::F
end

@inline _run_plan(::Tuple{}, x) = x
@inline _run_plan(funcs::Tuple, x) = _run_plan(Base.tail(funcs), first(funcs)(x))
@inline (p::CompiledPlan)(x) = _run_plan(p.funcs, x)

"""    compile_plan(dag, ids) -> CompiledPlan

Build a zero-overhead plan from ordered edge ids.

`mutates=true` edges get a deepcopy barrier, matching `tune!`, so execution never corrupts the caller's input.

```julia
dag = ChoiceDAG(:a)
add_edge!(dag, :inc, :a, :b, x -> x + 1)
plan = compile_plan(dag, [:inc])
plan(1)  # 2
```
"""
_barrier(fn::F) where {F} = x -> fn(deepcopy(x))
_compiled_fn(e::ChoiceEdge) = e.mutates ? _barrier(e.fn) : e.fn

function compile_plan(dag::ChoiceDAG, ids::AbstractVector{EdgeId})
    return CompiledPlan(Tuple(_compiled_fn(dag.edges[id]) for id in ids))
end

"""    load_plan(dag, plan_path) -> CompiledPlan

Load a TOML plan, validate its saved start against `dag.start` and that its edges chain to the saved target, and return an executable plan.

```julia
const PLAN = load_plan(dag, "examples/day00/plans/day00_part1.toml")
PLAN(lines)
```
"""
function load_plan(dag::ChoiceDAG, plan_path::AbstractString)
    data = TOML.parsefile(plan_path)
    ids = Symbol[Symbol(String(s)) for s in data["edges"]]
    target = Symbol(String(data["target"]))
    saved_start = String(data["start"])
    saved_start == String(dag.start) ||
        throw(
            ArgumentError(
                "plan $plan_path was saved from start $saved_start but dag.start is $(dag.start)",
            ),
        )
    cur = dag.start
    for id in ids
        haskey(dag.edges, id) ||
            throw(ArgumentError("plan $plan_path references unknown edge id $id"))
        e = dag.edges[id]
        e.src == cur || throw(
            ArgumentError(
                "plan $plan_path edge $id expects src $(e.src) but the previous edge ends at $cur",
            ),
        )
        cur = e.dst
    end
    cur == target ||
        throw(ArgumentError("plan $plan_path ends at $cur but declares target $target"))
    return compile_plan(dag, ids)
end
