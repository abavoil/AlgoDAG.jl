"""Identifier for a node in a [`ChoiceDAG`](@ref). Nodes name a value *and* its representation."""
const NodeId = Symbol

"""Identifier for an edge in a [`ChoiceDAG`](@ref). Edge ids are unique because plans serialize by id."""
const EdgeId = Symbol

"""    struct ChoiceEdge

An alternative implementation of one DAG transition.

Fields: `id`, `src`, `dst`, `fn::Function`, `mutates::Bool`. Set `mutates=true` when `fn` changes its input in place.
"""
struct ChoiceEdge
    id::EdgeId
    src::NodeId
    dst::NodeId
    fn::Function
    mutates::Bool
end

"""    mutable struct ChoiceDAG

A directed acyclic graph of alternative implementations. Build it with [`ChoiceDAG`](@ref) and [`add_edge!`](@ref).
"""
mutable struct ChoiceDAG
    start::NodeId
    nodes::Vector{NodeId}
    node_idx::Dict{NodeId,Int}
    edges::Dict{EdgeId,ChoiceEdge}
    adj::Dict{NodeId,Vector{ChoiceEdge}}
end

"""    ChoiceDAG(start::NodeId)

Create an empty DAG rooted at `start`.

```julia
dag = ChoiceDAG(:lines)
add_edge!(dag, :parse, :lines, :vecs, identity)
```
"""
function ChoiceDAG(start::NodeId)
    return ChoiceDAG(
        start,
        NodeId[start],
        Dict(start => 1),
        Dict{EdgeId,ChoiceEdge}(),
        Dict{NodeId,Vector{ChoiceEdge}}(start => ChoiceEdge[]),
    )
end

"""    add_edge!(dag, id, src, dst, fn; mutates=false) -> dag

Register an alternative transition. Throws `ArgumentError` naming `id` if it already exists.

```julia
dag = ChoiceDAG(:lines)
add_edge!(dag, :parse, :lines, :vecs, identity)
```
"""
function add_edge!(
    dag::ChoiceDAG,
    id::EdgeId,
    src::NodeId,
    dst::NodeId,
    fn::Function;
    mutates::Bool = false,
)
    haskey(dag.edges, id) && throw(
        ArgumentError(
            "duplicate edge id $id; edge ids must be unique because plans serialize by id",
        ),
    )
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

"""    is_acyclic(dag) -> Bool

Check the DAG invariant with `Graphs.is_cyclic`.

```julia
dag = ChoiceDAG(:a)
add_edge!(dag, :ab, :a, :b, identity)
is_acyclic(dag)  # true
```
"""
is_acyclic(dag::ChoiceDAG) = !Graphs.is_cyclic(_graph(dag))

# bfs_tree keeps every vertex of g, even unreachable ones; only the root and
# tree-edge destinations are actually reached.
function _reached_nodes(dag::ChoiceDAG, tree, root::Int)
    return union!(
        Set{NodeId}([dag.nodes[root]]),
        (dag.nodes[Graphs.dst(e)] for e in Graphs.edges(tree)),
    )
end

function _reachable_from(dag::ChoiceDAG, start::NodeId)
    return _reached_nodes(
        dag,
        Graphs.bfs_tree(_graph(dag), dag.node_idx[start]),
        dag.node_idx[start],
    )
end

function _can_reach(dag::ChoiceDAG, target::NodeId)
    return _reached_nodes(
        dag,
        Graphs.bfs_tree(_graph(dag), dag.node_idx[target]; dir = :in),
        dag.node_idx[target],
    )
end

function _topo_order(dag::ChoiceDAG, relevant::Set{NodeId})
    order = Graphs.topological_sort_by_dfs(_graph(dag))
    return [dag.nodes[i] for i in order if dag.nodes[i] in relevant]
end
