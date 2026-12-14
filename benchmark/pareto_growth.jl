# Bounded regression for issues #12 and #60: 20 layers, two alternatives each.
# Even layers trade time for bytes, odd layers trade time for allocations, and
# costs differ per layer. The uncapped frontier grows quadratically with depth
# instead of collapsing to `layers + 1`, so capping is real. With the default
# time_tol=0.01, tolerant pruning keeps extra options, so layers=20 prints
# uncapped=179; the pure quadratic (layers / 2 + 1)^2 = 121 appears only with
# time_tol=0.0. Default output ends in `capped=4 cap=4 uncapped=179`.
# Run: julia --project=. benchmark/pareto_growth.jl
using AlgoDAG

# Fixed measurements keep the frontier deterministic (cf. _FixedEdge in the tests).
struct _LayerEdge <: Function
    time::Float64
    bytes::Int
    allocs::Int
end
(e::_LayerEdge)(x) = x
AlgoDAG.measure_edge(e::_LayerEdge, x; mutates::Bool, seconds::Float64) =
    (time = e.time, allocs = e.allocs, bytes = e.bytes)

function growth_dag(layers::Int)
    dag = ChoiceDAG(:n0)
    for i = 0:(layers-1)
        # Dyadic seconds keep cumulative times exact: growth reflects costs, not rounding.
        fast_time = (i + 1) / 1024.0
        slow_time = 2 * fast_time
        base_bytes = 100 * (i + 1)
        if iseven(i)
            fast = _LayerEdge(fast_time, base_bytes + 64, 2)  # fast, more bytes
            slow = _LayerEdge(slow_time, base_bytes, 2)
        else
            fast = _LayerEdge(fast_time, base_bytes, 10)  # fast, more allocations
            slow = _LayerEdge(slow_time, base_bytes, 2)
        end
        AlgoDAG.add_edge!(dag, Symbol("fast", i), Symbol("n", i), Symbol("n", i+1), fast)
        AlgoDAG.add_edge!(dag, Symbol("slow", i), Symbol("n", i), Symbol("n", i+1), slow)
    end
    return dag, Symbol("n", layers)
end

# Importing the builder from tests must not re-run the whole benchmark.
if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    layers = 20
    cap = 4
    dag, target = growth_dag(layers)

    warnings = IOBuffer()
    capped, elapsed = Base.CoreLogging.with_logger(
        Base.CoreLogging.ConsoleLogger(warnings, Base.CoreLogging.Warn),
    ) do
        e = @elapsed r =
            tune_dag!(dag, target, 0; max_pareto = cap, seconds_per_edge = 0.001)
        (r, e)
    end
    warning = String(take!(warnings))
    @assert occursin("capped", warning) "max_pareto cap never fired"
    print(warning)
    uncapped =
        tune_dag!(dag, target, 0; max_pareto = typemax(Int), seconds_per_edge = 0.001)
    println(
        "layers=$layers elapsed=$(round(elapsed; digits=3))s capped=$(length(capped.pareto)) " *
        "cap=$cap uncapped=$(length(uncapped.pareto))",
    )
end
