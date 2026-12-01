using AlgoDAG
using Chairmarks
using Random
using Test

# Mixed precision: Float32 and Float64 alternatives agree numerically, but stay
# distinct node states so the type drift is visible (and warned about) at tune time.

# --- Problem data: deterministic, small test set + larger real set ---
function make_pairs(rng, n)
    x = rand(rng, n)
    y = rand(rng, n)
    return (x, y)
end

rng = MersenneTwister(20261201)
test_data = make_pairs(rng, 200)
real_data = make_pairs(rng, 2000)

# score = sum_i x_i * exp(-(x_i - y_i)^2), evaluated in the input's precision.
# Every kernel accumulates into zero(T), so Float32 and Float64 outputs really
# do have different concrete types.

function score_naive((x, y))
    T = eltype(x)
    s = zero(T)
    @inbounds for i in eachindex(x, y)
        s += x[i] * exp(-(x[i] - y[i])^2)
    end
    return s
end

function score_pairwise((x, y))
    T = eltype(x)
    terms = Vector{T}(undef, length(x))
    @inbounds for i in eachindex(x, y)
        terms[i] = x[i] * exp(-(x[i] - y[i])^2)
    end
    while length(terms) > 1
        n = length(terms)
        m = (n + 1) ÷ 2
        @inbounds for j = 1:(n÷2)
            terms[j] = terms[2j-1] + terms[2j]
        end
        isodd(n) && (terms[m] = terms[n])
        resize!(terms, m)
    end
    return isempty(terms) ? zero(T) : terms[1]
end

function score_kahan((x, y))
    T = eltype(x)
    s = zero(T)
    c = zero(T)
    @inbounds for i in eachindex(x, y)
        t = x[i] * exp(-(x[i] - y[i])^2)
        adj = t - c
        next = s + adj
        c = (next - s) - adj
        s = next
    end
    return s
end

# --- DAG: precision cast, then three summation strategies per precision ---
dag = AlgoDAG.ChoiceDAG(:data)
AlgoDAG.add_edge!(dag, :cast32, :data, :pairs32, d -> (Float32.(d[1]), Float32.(d[2])))
AlgoDAG.add_edge!(dag, :cast64, :data, :pairs64, d -> (Float64.(d[1]), Float64.(d[2])))

for (tag, node) in ((:f32, :pairs32), (:f64, :pairs64))
    AlgoDAG.add_edge!(dag, Symbol("naive_", tag), node, :score, score_naive)
    AlgoDAG.add_edge!(dag, Symbol("pairwise_", tag), node, :score, score_pairwise)
    AlgoDAG.add_edge!(dag, Symbol("kahan_", tag), node, :score, score_kahan)
end

plan_path = joinpath(@__DIR__, "..", "plans", "mixed_precision.toml")
mkpath(dirname(plan_path))

# Reference: Float64 Kahan on the test set.
reference = score_kahan((Float64.(test_data[1]), Float64.(test_data[2])))

res = AlgoDAG.tune!(
    dag,
    :score,
    real_data;
    plan_path = plan_path,
    test_input = test_data,
    expected_test = reference,
    rtol = 1e-5,
    atol = 1e-6,
    type_warning = :warn,
    seconds_per_edge = 0.01,
)

println("=== Bottleneck table ===")
show(stdout, MIME("text/plain"), res);
println()

println("\n=== Winning path ===")
println(AlgoDAG.best_plan(res))

println("\n=== Pareto options (path, seconds, bytes) ===")
for p in res.pareto
    println("  ", p.path, "  ", round(p.time; digits = 9), "s  ", p.bytes, " bytes")
end

println(
    "\nAll six kernels are semantically equal within rtol=1e-5/atol=1e-6, " *
    "but Float32 and Float64 results have different types. With type_warning=:warn " *
    "those edges are reported above: the values are right, yet downstream dispatch " *
    "and allocations can change — that is the type drift this flag surfaces.",
)

# --- Load the persisted plan and check it against the reference ---
const PLAN = AlgoDAG.load_plan(dag, plan_path)

@test AlgoDAG.semantic_equal(PLAN(test_data), reference; rtol = 1e-5, atol = 1e-6)
println("\nScore: ", PLAN(real_data))
display(@b $PLAN($real_data))
