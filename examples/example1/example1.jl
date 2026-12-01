using AlgoDAG
using Chairmarks
using Test
using Random

include("data.jl")
using .Example1Data

# ---------------------------------------------------------------------------
# Iteration 1: the beginner solution. Correct, but deliberately not optimal:
# untyped vectors, quadratic bubble sort, quadratic similarity scan.
# ---------------------------------------------------------------------------

function beginner_parse(lines)
    left = []            # untyped Vector{Any}: convenient, slow
    right = []
    for line in lines
        pieces = split(line)
        push!(left, parse(Int, pieces[1]))
        push!(right, parse(Int, pieces[2]))
    end
    return left, right
end

function bubble_sort!(v)
    for i = 1:length(v)
        for j = 1:(length(v)-i)
            if v[j] > v[j+1]
                v[j], v[j+1] = v[j+1], v[j]
            end
        end
    end
    return v
end

function beginner_part1(lines)
    left, right = beginner_parse(lines)
    bubble_sort!(left)
    bubble_sort!(right)
    total = 0
    for i in eachindex(left)
        total += abs(left[i] - right[i])
    end
    return total
end

function beginner_part2(lines)
    left, right = beginner_parse(lines)
    total = 0
    for a in left, b in right
        if a == b
            total += a
        end
    end
    return total
end

# ---------------------------------------------------------------------------
# Iteration 2: hand-written alternatives for each transition. Several
# representations are kept separate so the DP can choose per-node paths.
# ---------------------------------------------------------------------------

function parse_split(lines)
    n = length(lines)
    l1 = Vector{Int}(undef, n)
    l2 = Vector{Int}(undef, n)
    @inbounds for (i, line) in enumerate(lines)
        l1[i], l2[i] = parse.(Int, split(line))
    end
    return (l1, l2)
end

function parse_manual(lines)
    n = length(lines)
    l1 = Vector{Int}(undef, n)
    l2 = Vector{Int}(undef, n)
    @inbounds for (i, line) in enumerate(lines)
        cu = codeunits(line)
        len = length(cu)
        j = 1
        a = 0
        while j <= len && cu[j] != UInt8(' ')
            a = 10a + Int(cu[j] - UInt8('0'))
            j += 1
        end
        while j <= len && cu[j] == UInt8(' ')
            j += 1
        end
        b = 0
        while j <= len
            b = 10b + Int(cu[j] - UInt8('0'))
            j += 1
        end
        l1[i] = a
        l2[i] = b
    end
    return (l1, l2)
end

function mergesort(v::AbstractVector{Int})
    n = length(v)
    n <= 1 && return collect(v)
    mid = n ÷ 2
    a = mergesort(v[1:mid])
    b = mergesort(v[(mid+1):end])
    out = Vector{Int}(undef, n)
    i = j = k = 1
    while i <= length(a) && j <= length(b)
        if a[i] <= b[j]
            out[k] = a[i]
            i += 1
        else
            out[k] = b[j]
            j += 1
        end
        k += 1
    end
    while i <= length(a)
        out[k] = a[i]
        i += 1
        k += 1
    end
    while j <= length(b)
        out[k] = b[j]
        j += 1
        k += 1
    end
    return out
end

function partition!(v::Vector{Int}, lo::Int, hi::Int)
    pivot = v[hi]
    i = lo - 1
    for j = lo:(hi-1)
        if v[j] <= pivot
            i += 1
            v[i], v[j] = v[j], v[i]
        end
    end
    v[i+1], v[hi] = v[hi], v[i+1]
    return i + 1
end

function quicksort!(v::Vector{Int}, lo::Int = 1, hi::Int = length(v))
    if lo < hi
        p = partition!(v, lo, hi)
        quicksort!(v, lo, p - 1)
        quicksort!(v, p + 1, hi)
    end
    return v
end

function insertionsort!(v::Vector{Int})
    for i = 2:length(v)
        key = v[i]
        j = i - 1
        while j >= 1 && v[j] > key
            v[j+1] = v[j]
            j -= 1
        end
        v[j+1] = key
    end
    return v
end

sort_builtin((l1, l2)) = (sort(l1), sort(l2))
sort_merge((l1, l2)) = (mergesort(l1), mergesort(l2))
sort_quick((l1, l2)) = (quicksort!(copy(l1)), quicksort!(copy(l2)))
sort_insertion((l1, l2)) = (insertionsort!(copy(l1)), insertionsort!(copy(l2)))

# The parse edges allocate fresh vectors, so sorting them in place is safe both
# during tuning (deepcopied for mutating edges) and in the compiled plan.
function sort_inplace!((l1, l2))
    sort!(l1)
    sort!(l2)
    return (l1, l2)
end

p1_broadcast((l1, l2)) = sum(abs.(l1 .- l2))
function p1_loop((l1, l2))
    s = 0
    @inbounds @simd for i in eachindex(l1, l2)
        s += abs(l1[i] - l2[i])
    end
    return s
end
p1_zip((l1, l2)) = sum(((a, b),) -> abs(a - b), zip(l1, l2))

function hist_dict((l1, l2))
    c1 = Dict{Int,Int}()
    c2 = Dict{Int,Int}()
    sizehint!(c1, length(l1))
    sizehint!(c2, length(l2))
    for v in l1
        c1[v] = get(c1, v, 0) + 1
    end
    for v in l2
        c2[v] = get(c2, v, 0) + 1
    end
    return (c1, c2)
end

function runs(v::Vector{Int})
    out = Tuple{Int,Int}[]
    i = 1
    while i <= length(v)
        x = v[i]
        c = 0
        while i <= length(v) && v[i] == x
            c += 1
            i += 1
        end
        push!(out, (x, c))
    end
    return out
end
hist_rle((l1, l2)) = (runs(l1), runs(l2))

p2_dict((c1, c2)) = sum(v * get(c2, v, 0) for v in keys(c1))
function p2_rle((r1, r2))
    s = 0
    i = j = 1
    @inbounds while i <= length(r1) && j <= length(r2)
        v1, n1 = r1[i]
        v2, n2 = r2[j]
        if v1 == v2
            s += v1 * n1 * n2
            i += 1
            j += 1
        elseif v1 < v2
            i += 1
        else
            j += 1
        end
    end
    return s
end

# Zero-allocation weighted scan straight over the sorted vectors: no histogram
# object is built, so this path skips both histogram nodes entirely.
function p2_sorted_scan((l1, l2))
    s = 0
    i = j = 1
    n1, n2 = length(l1), length(l2)
    @inbounds while i <= n1 && j <= n2
        v = l1[i]
        if l2[j] < v
            j += 1
        elseif l2[j] > v
            i += 1
        else
            c1 = 0
            while i <= n1 && l1[i] == v
                c1 += 1
                i += 1
            end
            c2 = 0
            while j <= n2 && l2[j] == v
                c2 += 1
                j += 1
            end
            s += v * c1 * c2
        end
    end
    return s
end

# A different representation for part 2: only count the right column, then
# walk the unsorted left column. Skips sorting altogether.
function counts_right((l1, l2))
    c2 = Dict{Int,Int}()
    sizehint!(c2, length(l2))
    for v in l2
        c2[v] = get(c2, v, 0) + 1
    end
    return (l1, c2)
end
p2_left_counts((l1, c2)) = sum(v * get(c2, v, 0) for v in l1)

# ---------------------------------------------------------------------------
# Assemble the general DAG and tune it.
# ---------------------------------------------------------------------------

dag = ChoiceDAG(:lines)
add_edge!(dag, :parse_split, :lines, :pairs, parse_split)
add_edge!(dag, :parse_manual, :lines, :pairs, parse_manual)
add_edge!(dag, :sort_builtin, :pairs, :sorted, sort_builtin)
add_edge!(dag, :sort_inplace!, :pairs, :sorted, sort_inplace!; mutates = true)
add_edge!(dag, :sort_merge, :pairs, :sorted, sort_merge)
add_edge!(dag, :sort_quick, :pairs, :sorted, sort_quick)
add_edge!(dag, :sort_insertion, :pairs, :sorted, sort_insertion)
add_edge!(dag, :p1_broadcast, :sorted, :part1, p1_broadcast)
add_edge!(dag, :p1_loop, :sorted, :part1, p1_loop)
add_edge!(dag, :p1_zip, :sorted, :part1, p1_zip)
add_edge!(dag, :hist_dict, :sorted, :hist_dict, hist_dict)
add_edge!(dag, :hist_rle, :sorted, :hist_rle, hist_rle)
add_edge!(dag, :p2_dict, :hist_dict, :part2, p2_dict)
add_edge!(dag, :p2_rle, :hist_rle, :part2, p2_rle)
add_edge!(dag, :p2_sorted_scan, :sorted, :part2, p2_sorted_scan)
add_edge!(dag, :counts_right, :pairs, :left_counts, counts_right)
add_edge!(dag, :p2_left_counts, :left_counts, :part2, p2_left_counts)

test_lines = readlines(joinpath(@__DIR__, "data_test.txt"))
real_lines = readlines(joinpath(@__DIR__, "data.txt"))

b1 = @b beginner_part1($real_lines)
b2 = @b beginner_part2($real_lines)

println("=== Iteration 1: beginner solution ===")
@test beginner_part1(test_lines) == 11
@test beginner_part2(test_lines) == 13
println("part1 = ", beginner_part1(real_lines), "  part2 = ", beginner_part2(real_lines))
display(b1)
display(b2)

println("\n=== Iteration 2: tuning ", length(dag.edges), " alternative edges ===")
mkpath(joinpath(@__DIR__, "..", "plans"))
res1 = AlgoDAG.tune!(
    dag,
    :part1,
    real_lines;
    plan_path = joinpath(@__DIR__, "..", "plans", "example1_part1.toml"),
    test_input = test_lines,
    expected_test = 11,
    seconds_per_edge = 0.01,
)
res2 = AlgoDAG.tune!(
    dag,
    :part2,
    real_lines;
    plan_path = joinpath(@__DIR__, "..", "plans", "example1_part2.toml"),
    test_input = test_lines,
    expected_test = 13,
    seconds_per_edge = 0.01,
)

println("\n--- Part 1 bottleneck breakdown ---");
show(stdout, MIME("text/plain"), res1);
println()
println("Optimal part 1 path: ", res1.path)
println("--- Part 2 bottleneck breakdown ---");
show(stdout, MIME("text/plain"), res2);
println()
println("Optimal part 2 path: ", res2.path)
println("Pareto options: part1=", length(res1.pareto), " part2=", length(res2.pareto))
println("Part 1 Pareto (time vs bytes):")
for (k, p) in enumerate(res1.pareto)
    println(
        "  ",
        k,
        ": time=",
        round(p.time; digits = 9),
        "s bytes=",
        p.bytes,
        " path=",
        p.path,
    )
end
println("Part 2 Pareto (time vs bytes):")
for (k, p) in enumerate(res2.pareto)
    println(
        "  ",
        k,
        ": time=",
        round(p.time; digits = 9),
        "s bytes=",
        p.bytes,
        " path=",
        p.path,
    )
end

const PLAN1 =
    AlgoDAG.load_plan(dag, joinpath(@__DIR__, "..", "plans", "example1_part1.toml"))
const PLAN2 =
    AlgoDAG.load_plan(dag, joinpath(@__DIR__, "..", "plans", "example1_part2.toml"))
@test PLAN1(test_lines) == 11
@test PLAN2(test_lines) == 13
@test PLAN1(real_lines) == beginner_part1(real_lines)
@test PLAN2(real_lines) == beginner_part2(real_lines)

p1 = @b PLAN1($real_lines)
p2 = @b PLAN2($real_lines)

println("\n=== Final showcase ===")
println("answers: part1=", PLAN1(real_lines), "  part2=", PLAN2(real_lines))
println(
    "verified against beginner solution: ",
    PLAN1(real_lines) == beginner_part1(real_lines),
    " / ",
    PLAN2(real_lines) == beginner_part2(real_lines),
)
println()
println(
    "part1  beginner: ",
    round(b1.time * 1e6; digits = 1),
    " us, ",
    b1.allocs,
    " allocs, ",
    b1.bytes,
    " bytes",
)
println(
    "       tuned:    ",
    round(p1.time * 1e6; digits = 2),
    " us, ",
    p1.allocs,
    " allocs, ",
    p1.bytes,
    " bytes   (",
    round(b1.time / p1.time; digits = 1),
    "x faster)",
)
println(
    "part2  beginner: ",
    round(b2.time * 1e6; digits = 1),
    " us, ",
    b2.allocs,
    " allocs, ",
    b2.bytes,
    " bytes",
)
println(
    "       tuned:    ",
    round(p2.time * 1e6; digits = 2),
    " us, ",
    p2.allocs,
    " allocs, ",
    p2.bytes,
    " bytes   (",
    round(b2.time / p2.time; digits = 1),
    "x faster)",
)
println()
println("winning paths: part1=", res1.path, "  part2=", res2.path)
println(
    "estimated times: part1=",
    round(res1.estimated_time * 1e6; digits = 2),
    " us  part2=",
    round(res2.estimated_time * 1e6; digits = 2),
    " us",
)
println("Pareto options: part1=", length(res1.pareto), "  part2=", length(res2.pareto))
display(p1)
display(p2)
