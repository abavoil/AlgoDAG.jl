# self_tuning.jl — an application that tunes its own hot helper.
#
# DESIGN ANSWER: should slower code be discarded, moved to a "loser code" folder,
# or kept next to the winning path?
#
#   KEEP ALL VERIFIED ALTERNATIVES IN THE SAME SOURCE FILE. They ARE the search
#   space for future re-tuning: hardware, data distributions and Julia versions
#   change, so today's loser can be tomorrow's winner.
#   - Do NOT make a "loser code" folder: it duplicates code and lets the copies
#     drift out of sync with the winner (two sources of truth).
#   - The plan TOML is the *data* record: it holds the winner AND every edge's
#     time/allocations/bytes. Nothing is deleted just to "remember" a loser.
#   - Only the winning path is baked into a `const CompiledPlan` (zero overhead).
#   - Code that FAILS correctness verification is a separate matter and may be
#     archived. Verified alternatives must stay where the tuner can find them.

using AlgoDAG, Chairmarks, Random, Test

# --- The hot helper: frequency counting of integer IDs in 1:K ----------------
# All three implementations produce the SAME representation — a Vector{Int} of
# length K where c[i] is the count of id i — so they are interchangeable edges
# into the :counts node. Different representations would be different nodes.

const K = 64

# Alternative 1: Dict accumulation, then materialize into the counts vector.
function counts_dict(ids::Vector{Int})
    d = Dict{Int,Int}()
    for id in ids
        d[id] = get(d, id, 0) + 1
    end
    c = zeros(Int, K)
    for (id, n) in d
        c[id] = n
    end
    return c
end

# Alternative 2: sort + run-length. Consumes the separate :sorted representation.
function counts_rle(sorted::Vector{Int})
    c = zeros(Int, K)
    i = firstindex(sorted)
    last = lastindex(sorted)
    while i <= last
        v = sorted[i]
        n = 0
        while i <= last && sorted[i] == v
            n += 1
            i += 1
        end
        c[v] = n
    end
    return c
end

# Alternative 3: fixed-vector counting — one allocation, direct indexing.
function counts_vec(ids::Vector{Int})
    c = zeros(Int, K)
    @inbounds for id in ids
        c[id] += 1
    end
    return c
end

sort_ids(ids::Vector{Int}) = sort(ids)

# Representative consumer downstream of every counts alternative.
score(counts::Vector{Int}) = sum(i * counts[i] for i in eachindex(counts))

# Independent reference (different algorithm) used only for cross-checking.
function reference(ids::Vector{Int})
    d = Dict{Int,Int}()
    for id in ids
        d[id] = get(d, id, 0) + 1
    end
    return sum(id * n for (id, n) in d)
end

# --- Assemble the ChoiceDAG (node names encode value + representation) -------
# Qualified calls: the user's startup.jl loads BenchmarkTools/Graphs, which
# makes the unqualified exports ambiguous in standalone scripts.
dag = AlgoDAG.ChoiceDAG(:ids)
AlgoDAG.add_edge!(dag, :count_dict, :ids, :counts, counts_dict)
AlgoDAG.add_edge!(dag, :count_vec, :ids, :counts, counts_vec)
AlgoDAG.add_edge!(dag, :sort_ids, :ids, :sorted, sort_ids)
AlgoDAG.add_edge!(dag, :count_rle, :sorted, :counts, counts_rle)
AlgoDAG.add_edge!(dag, :score, :counts, :score, score)

# --- Deterministic inputs ----------------------------------------------------
rng = MersenneTwister(20261201)
test_ids = rand(rng, 1:K, 64)
real_ids = rand(rng, 1:K, 200_000)
expected_test = reference(test_ids)

# --- Self-tune: verify alternatives, time them, save the winner + all timings -
plan_path = joinpath(@__DIR__, "..", "plans", "self_tuning_demo.toml")
mkpath(dirname(plan_path))

res = AlgoDAG.tune!(
    dag,
    :score,
    real_ids;
    plan_path = plan_path,
    test_input = test_ids,
    expected_test = expected_test,
    seconds_per_edge = 0.05,
    rtol = 1e-8,
    atol = 1e-10,
    type_warning = :warn,
)

println("\n=== Bottleneck table (* = edge in winning path) ===")
show(stdout, MIME("text/plain"), res)
println()

println("Winning path : ", AlgoDAG.best_plan(res))
println("Lowest-memory plan : ", AlgoDAG.best_plan(res; criterion = :memory))
println("Pareto options (time / bytes):")
for (i, p) in enumerate(res.pareto)
    println(
        "  ",
        i,
        ". ",
        p.path,
        "  ",
        round(p.time; digits = 9),
        "s  ",
        p.bytes,
        " bytes",
    )
end

println("\n=== Loser-code policy ===")
println("Keep verified alternatives in ONE source file — they are the search")
println("space for future re-tuning. No 'loser code' folder (duplicate + drift).")
println("The TOML holds the winner and every edge timing; only the winner is")
println("baked into a const plan. Failed verification may be archived; verified")
println("alternatives stay. hardware/data/Julia change — today's loser may win.")

# --- Load the saved winner into a const and verify against the reference ------
const PLAN = AlgoDAG.load_plan(dag, plan_path)

@test AlgoDAG.semantic_equal(PLAN(test_ids), expected_test; rtol = 1e-8, atol = 1e-10)
@test PLAN(test_ids) == expected_test
@test PLAN(real_ids) == reference(real_ids)

println("\nAnswer on real input: ", PLAN(real_ids))
display(@b PLAN($real_ids))
