struct CompiledPlan{F<:Tuple}
    funcs::F
end

@inline _run_plan(::Tuple{}, x) = x
@inline _run_plan(funcs::Tuple, x) = _run_plan(Base.tail(funcs), first(funcs)(x))
@inline (p::CompiledPlan)(x) = _run_plan(p.funcs, x)

function compile_plan(dag::ChoiceDAG, ids::AbstractVector{EdgeId})
    return CompiledPlan(Tuple(dag.edges[id].fn for id in ids))
end
