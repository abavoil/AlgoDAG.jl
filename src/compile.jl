"""    struct CompiledPlan{F<:Tuple}

A concrete tuple of functions unrolled at call time. Bind it to a `const` for zero dispatch; mutating edges pay one deepcopy.
"""
struct CompiledPlan{F<:Tuple}
    funcs::F
end

@inline _run_plan(::Tuple{}, x) = x
@inline _run_plan(funcs::Tuple, x) = _run_plan(Base.tail(funcs), first(funcs)(x))
@inline (p::CompiledPlan)(x) = _run_plan(p.funcs, x)

_barrier(fn::F) where {F} = x -> fn(deepcopy(x))
_compiled_fn(e::ChoiceEdge) = e.mutates ? _barrier(e.fn) : e.fn

# `start === nothing` leaves the first edge's src unchecked (compile_plan has no start).
function _validate_chain(
    dag::ChoiceDAG,
    ids::AbstractVector{EdgeId},
    context::AbstractString,
    start::Union{Nothing,NodeId},
)
    cur = start
    for id in ids
        haskey(dag.edges, id) ||
            throw(ArgumentError("$context references unknown edge id $id"))
        e = dag.edges[id]
        if cur !== nothing && e.src != cur
            throw(
                ArgumentError(
                    "$context edge $id expects src $(e.src) but the previous edge ends at $cur",
                ),
            )
        end
        cur = e.dst
    end
    return cur
end

"""    compile_plan(dag, ids) -> CompiledPlan

Build a zero-overhead plan from ordered edge ids.

`mutates=true` edges get a deepcopy barrier, matching `tune_dag!`, so execution never corrupts the caller's input.

```julia
dag = ChoiceDAG(:a)
add_edge!(dag, :inc, :a, :b, x -> x + 1)
plan = compile_plan(dag, [:inc])
plan(1)  # 2
```
"""
function compile_plan(dag::ChoiceDAG, ids::AbstractVector{EdgeId})
    _validate_chain(dag, ids, "compile_plan", nothing)
    return CompiledPlan(Tuple(_compiled_fn(dag.edges[id]) for id in ids))
end

function _plan_field(
    data::AbstractDict,
    path::AbstractString,
    key::AbstractString,
    ::Type{T},
) where {T}
    haskey(data, key) || throw(ArgumentError("plan $path is missing required field $key"))
    value = data[key]
    value isa T ||
        throw(ArgumentError("plan $path field $key must be $T, got $(typeof(value))"))
    return value::T
end

"""    load_plan(dag, plan_path) -> CompiledPlan

Load a TOML plan, validate its saved start against `dag.start` and that its edges chain to the saved target, and return an executable plan.

The plan below is generated and gitignored, so run `make day00` before loading it.

```julia
const PLAN = load_plan(dag, "examples/day00/plans/day00_part1.toml")
PLAN(lines)
```

Throws `ArgumentError` when a required field is missing or has the wrong type (including non-string `edges`), when the saved `start` differs from `dag.start`, when an edge id is unknown or the ids do not chain from `start`, or when the chain ends somewhere other than the declared `target`.
"""
function load_plan(dag::ChoiceDAG, plan_path::AbstractString)
    data = TOML.parsefile(plan_path)
    raw_edges = _plan_field(data, plan_path, "edges", AbstractVector)
    # Narrow each element into a concrete Symbol vector instead of letting
    # TOML's `Any`-typed values propagate through a comprehension.
    ids = EdgeId[]
    for s in raw_edges
        s isa AbstractString ||
            throw(ArgumentError("plan $plan_path field edges must contain strings"))
        push!(ids, Symbol(String(s)))
    end
    target = Symbol(String(_plan_field(data, plan_path, "target", AbstractString)))
    saved_start = String(_plan_field(data, plan_path, "start", AbstractString))
    saved_start == String(dag.start) || throw(
        ArgumentError(
            "plan $plan_path was saved from start $saved_start but dag.start is $(dag.start)",
        ),
    )
    cur = _validate_chain(dag, ids, "plan $plan_path", dag.start)
    cur == target ||
        throw(ArgumentError("plan $plan_path ends at $cur but declares target $target"))
    return compile_plan(dag, ids)
end
