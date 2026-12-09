# Bounded regression for issue #12: 20 layers, two alternatives each — one
# fast/high-bytes, one slow/low-bytes. Uncapped the frontier doubles every layer
# (2^20) and dominance pruning is O(n^2); with the default max_pareto=32 cap,
# tune_dag! stays bounded. Run: julia --project=. benchmark/pareto_growth.jl
using AlgoDAG

layers = 20
sink = Ref{Any}()
acc = Ref(0)
fast_edge(x) = (sink[] = Vector{Int}(undef, 1000); x)
slow_edge(x) = (s = 0; @inbounds for k = 1:100_000
    s = (s * 48271 + 1) % typemax(Int32)
end; acc[] = s; x)

dag = ChoiceDAG(:n0)
for i = 0:(layers-1)
    AlgoDAG.add_edge!(dag, Symbol("fast", i), Symbol("n", i), Symbol("n", i+1), fast_edge)
    AlgoDAG.add_edge!(dag, Symbol("slow", i), Symbol("n", i), Symbol("n", i+1), slow_edge)
end

elapsed =
    @elapsed res = AlgoDAG.tune_dag!(dag, Symbol("n", layers), 0; seconds_per_edge = 0.001)
println(
    "layers=$layers elapsed=$(round(elapsed; digits=3))s pareto=$(length(res.pareto)) cap=32",
)
