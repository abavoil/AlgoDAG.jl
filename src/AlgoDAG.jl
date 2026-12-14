"""
    AlgoDAG

Turn a DAG of alternative implementations into a verified, benchmarked, zero-overhead execution plan.

Main entry points: `ChoiceDAG`/`add_edge!` build the graph, `tune_dag!` verifies and benchmarks it, `best_plan` selects a path, and `compile_plan`/`load_plan` produce an executable plan. Worked examples live under `examples/` and in the [documentation](https://abavoil.github.io/AlgoDAG.jl/).
"""
module AlgoDAG

using Chairmarks: @b
import Graphs
import TOML

include("equivalence.jl")
include("graph.jl")
include("tune.jl")
include("compile.jl")
include("visualize.jl")
include("report.jl")

export NodeId, EdgeId, ChoiceEdge, ChoiceDAG, add_edge!, is_acyclic
export semantic_equal, measure_edge, tune_dag!, TuneResult, ParetoOption, best_plan
export CompiledPlan, compile_plan, load_plan, to_mermaid, report_markdown

end # module AlgoDAG
