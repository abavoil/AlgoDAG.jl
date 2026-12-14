using AlgoDAG
using Graphs
using Test

# Apply AlgoDAG to AlgoDAG: tune the internal topo-sort / DP / backtrack
# implementations the package itself uses, and save the winning plan.

function adjacency_graph(dag::ChoiceDAG)
    g = Graphs.SimpleDiGraph(length(dag.nodes))
    for e in values(dag.edges)
        Graphs.add_edge!(g, dag.node_idx[e.src], dag.node_idx[e.dst])
    end
    return g
end

function topo_graph(x)
    order = [x.dag.nodes[i] for i in Graphs.topological_sort_by_dfs(adjacency_graph(x.dag))]
    return (order = order, dag = x.dag, times = x.times)
end

function topo_dfs(x)
    seen = Set{NodeId}()
    out = NodeId[]
    function visit(n::NodeId)
        n in seen && return
        push!(seen, n)
        for e in get(x.dag.adj, n, ChoiceEdge[])
            visit(e.dst)
        end
        push!(out, n)
    end
    for n in x.dag.nodes
        visit(n)
    end
    return (order = reverse(out), dag = x.dag, times = x.times)
end

topo_idx(x) = (order = copy(x.dag.nodes), dag = x.dag, times = x.times)

function dp_dict(x)
    dist = Dict{NodeId,Float64}(n => Inf for n in x.dag.nodes)
    prev = Dict{NodeId,EdgeId}()
    dist[x.dag.start] = 0.0
    for u in x.order
        for e in get(x.dag.adj, u, ChoiceEdge[])
            cand = dist[u] + get(x.times, e.id, 0.0)
            if cand < dist[e.dst]
                dist[e.dst] = cand
                prev[e.dst] = e.id
            end
        end
    end
    return (dist = dist, prev = prev, dag = x.dag, order = x.order)
end

function dp_array(x)
    n = length(x.dag.nodes)
    dist = fill(Inf, n)
    prev = fill(:none, n)
    dist[1] = 0.0
    for u in x.order
        ui = x.dag.node_idx[u]
        for e in get(x.dag.adj, u, ChoiceEdge[])
            vi = x.dag.node_idx[e.dst]
            cand = dist[ui] + get(x.times, e.id, 0.0)
            if cand < dist[vi]
                dist[vi] = cand
                prev[vi] = e.id
            end
        end
    end
    d = Dict{NodeId,Float64}(x.dag.nodes[i] => dist[i] for i = 1:n)
    p = Dict{NodeId,EdgeId}(x.dag.nodes[i] => prev[i] for i = 1:n if prev[i] !== :none)
    return (dist = d, prev = p, dag = x.dag, order = x.order)
end

function backtrack(x)
    path = EdgeId[]
    cur = last(x.dag.nodes)
    while cur != x.dag.start
        eid = x.prev[cur]
        pushfirst!(path, eid)
        cur = x.dag.edges[eid].src
    end
    return path
end

function backtrack_reverse(x)
    tmp = EdgeId[]
    cur = last(x.dag.nodes)
    while cur != x.dag.start
        eid = x.prev[cur]
        push!(tmp, eid)
        cur = x.dag.edges[eid].src
    end
    return reverse(tmp)
end

function work_dag(n::Int)
    d = AlgoDAG.ChoiceDAG(:s0)
    for i = 1:n
        AlgoDAG.add_edge!(d, Symbol(:w, i), Symbol(:s, i - 1), Symbol(:s, i), identity)
    end
    return d
end

work_times(n::Int) = Dict{EdgeId,Float64}(Symbol(:w, i) => 0.001i for i = 1:n)

meta = AlgoDAG.ChoiceDAG(:work)
AlgoDAG.add_edge!(meta, :topo_graph, :work, :order, topo_graph)
AlgoDAG.add_edge!(meta, :topo_dfs, :work, :order, topo_dfs)
AlgoDAG.add_edge!(meta, :topo_idx, :work, :order, topo_idx)
AlgoDAG.add_edge!(meta, :dp_dict, :order, :result, dp_dict)
AlgoDAG.add_edge!(meta, :dp_array, :order, :result, dp_array)
AlgoDAG.add_edge!(meta, :backtrack, :result, :path, backtrack)
AlgoDAG.add_edge!(meta, :backtrack_reverse, :result, :path, backtrack_reverse)

test_input = (dag = work_dag(3), times = work_times(3))
real_input = (dag = work_dag(50), times = work_times(50))
expected_test = [Symbol(:w, i) for i = 1:3]

plan_dir = joinpath(@__DIR__, "plans")
mkpath(plan_dir)
plan_path = joinpath(plan_dir, "self_tune.toml")

res = AlgoDAG.tune_dag!(
    meta,
    :path,
    real_input;
    plan_path = plan_path,
    test_input = test_input,
    expected_test = expected_test,
    seconds_per_edge = 0.01,
)

println("=== AlgoDAG applied to AlgoDAG ===")
show(stdout, MIME("text/plain"), res)
println()
println("Winning internal path: ", res.path)
println("Default plan (near-ties resolved): ", AlgoDAG.best_plan(res))
println("Lowest-memory option: ", AlgoDAG.best_plan(res; criterion = :memory))

const SELF_PLAN = AlgoDAG.load_plan(meta, plan_path)
@test SELF_PLAN(real_input) == [Symbol(:w, i) for i = 1:50]
println("Saved plan: ", plan_path)
