module AlgoDAG

using Chairmarks
using Graphs
using Preferences
using TOML

include("graph.jl")
include("tune.jl")
include("compile.jl")

export NodeId, EdgeId, ChoiceEdge, ChoiceDAG, add_edge!, is_acyclic
export CompiledPlan, compile_plan

end # module AlgoDAG
