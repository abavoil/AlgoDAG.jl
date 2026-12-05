module AlgoDAG

using Chairmarks
using Graphs
using TOML

include("equivalence.jl")
include("graph.jl")
include("tune.jl")
include("compile.jl")
include("visualize.jl")

export NodeId, EdgeId, ChoiceEdge, ChoiceDAG, add_edge!, is_acyclic
export semantic_equal, measure_edge, tune!, TuneResult, ParetoOption, best_plan
export CompiledPlan, compile_plan, load_plan, to_mermaid

end # module AlgoDAG
