using AlgoDAG, Chairmarks, Test

# --- Candidate implementations (written by human or AI agent) ---

# Node :lines -> :vecs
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

# Node :vecs -> :sorted_vecs
sort_std((l1, l2)) = (sort(l1), sort(l2))
sort_inplace!((l1, l2)) = (sort!(l1); sort!(l2); (l1, l2))

# Node :sorted_vecs -> :part1
p1_broadcast((l1, l2)) = sum(abs.(l1 .- l2))
function p1_loop((l1, l2))
    s = 0
    @inbounds @simd for i in eachindex(l1, l2)
        s += abs(l1[i] - l2[i])
    end
    return s
end

# Node :vecs -> :part2 (unsorted options)
p2_naive((l1, l2)) =
    sum(x * count(==(x), l1) * count(==(x), l2) for x in intersect(unique(l1), unique(l2)))
function p2_dict((l1, l2))
    c2 = Dict{Int,Int}()
    sizehint!(c2, length(l2))
    for v in l2
        c2[v] = get(c2, v, 0) + 1
    end
    s = 0
    for v in l1
        s += v * get(c2, v, 0)
    end
    return s
end

# Node :sorted_vecs -> :part2 (exploiting sorted state!)
function p2_two_pointer((l1, l2))
    s = 0
    i, j = 1, 1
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

# --- Assemble ChoiceDAG ---
dag = AlgoDAG.ChoiceDAG(:lines)
AlgoDAG.add_edge!(dag, :parse_split, :lines, :vecs, parse_split)
AlgoDAG.add_edge!(dag, :parse_manual, :lines, :vecs, parse_manual)
AlgoDAG.add_edge!(dag, :sort_std, :vecs, :sorted_vecs, sort_std)
AlgoDAG.add_edge!(dag, :sort_inplace!, :vecs, :sorted_vecs, sort_inplace!; mutates = true)
AlgoDAG.add_edge!(dag, :p1_broadcast, :sorted_vecs, :part1, p1_broadcast)
AlgoDAG.add_edge!(dag, :p1_loop, :sorted_vecs, :part1, p1_loop)
AlgoDAG.add_edge!(dag, :p2_naive, :vecs, :part2, p2_naive)
AlgoDAG.add_edge!(dag, :p2_dict, :vecs, :part2, p2_dict)
AlgoDAG.add_edge!(dag, :p2_twoptr, :sorted_vecs, :part2, p2_two_pointer)

test_lines = readlines(joinpath(@__DIR__, "data", "day00_test.txt"))
real_lines = readlines(joinpath(@__DIR__, "data", "day00.txt"))

# --- Mode 1: Tune & Save Optimal Paths ---
plan_dir = joinpath(@__DIR__, "plans")
mkpath(plan_dir)
p1_path = joinpath(plan_dir, "day00_part1.toml")
p2_path = joinpath(plan_dir, "day00_part2.toml")
if "--tune" in ARGS || !isfile(p1_path) || !isfile(p2_path)
    res1 = AlgoDAG.tune_dag!(
        dag,
        :part1,
        real_lines;
        plan_path = p1_path,
        test_input = test_lines,
        expected_test = 11,
    )
    res2 = AlgoDAG.tune_dag!(
        dag,
        :part2,
        real_lines;
        plan_path = p2_path,
        test_input = test_lines,
        expected_test = 31,
    )
    @info "Optimal paths saved" part1=res1.path part2=res2.path
end

# --- Mode 2: Load & Execute with Zero Overhead ---
const SOLVE_P1 = AlgoDAG.load_plan(dag, p1_path)
const SOLVE_P2 = AlgoDAG.load_plan(dag, p2_path)

@test SOLVE_P1(test_lines) == 11
@test SOLVE_P2(test_lines) == 31

println("Part 1: ", SOLVE_P1(real_lines))
println("Part 2: ", SOLVE_P2(real_lines))
display(@b SOLVE_P1($real_lines))
display(@b SOLVE_P2($real_lines))
