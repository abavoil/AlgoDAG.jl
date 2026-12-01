const NodeId = Symbol
const EdgeId = Symbol

struct ChoiceEdge
    id::EdgeId
    src::NodeId
    dst::NodeId
    fn::Function
    mutates::Bool
end

mutable struct ChoiceDAG
    start::NodeId
    nodes::Vector{NodeId}
    node_idx::Dict{NodeId,Int}
    edges::Dict{EdgeId,ChoiceEdge}
    adj::Dict{NodeId,Vector{ChoiceEdge}}
end

function ChoiceDAG(start::NodeId)
    return ChoiceDAG(
        start,
        NodeId[start],
        Dict(start => 1),
        Dict{EdgeId,ChoiceEdge}(),
        Dict{NodeId,Vector{ChoiceEdge}}(start => ChoiceEdge[]),
    )
end

function add_edge!(
    dag::ChoiceDAG,
    id::EdgeId,
    src::NodeId,
    dst::NodeId,
    fn::Function;
    mutates::Bool = false,
)
    haskey(dag.edges, id) && throw(ArgumentError("duplicate edge id: $id"))
    for n in (src, dst)
        if !haskey(dag.node_idx, n)
            push!(dag.nodes, n)
            dag.node_idx[n] = length(dag.nodes)
            dag.adj[n] = ChoiceEdge[]
        end
    end
    e = ChoiceEdge(id, src, dst, fn, mutates)
    dag.edges[id] = e
    push!(dag.adj[src], e)
    return dag
end

function _graph(dag::ChoiceDAG)
    g = Graphs.SimpleDiGraph(length(dag.nodes))
    for e in values(dag.edges)
        Graphs.add_edge!(g, dag.node_idx[e.src], dag.node_idx[e.dst])
    end
    return g
end

is_acyclic(dag::ChoiceDAG) = !Graphs.is_cyclic(_graph(dag))
