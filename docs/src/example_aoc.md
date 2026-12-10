# Advent of Code

> **User story:** As a competitive programmer or an LLM agent, I want a few candidate implementations per step, the machine to prove they agree on the sample, and the fastest verified combination to be saved — so that I can trust the answer and rerun it tomorrow without re-tuning. (See [Use cases on Home](@ref "Use cases").)

One problem, followed from a beginner script to an LLM-assisted search. The runnable versions are [`examples/day00/day00.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/day00/day00.jl) (minimal workflow) and [`examples/example_aoc/example_aoc.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/example_aoc/example_aoc.jl) (the full search).

## 1. Initial script

The "before" picture is deliberately naive: untyped vectors, bubble sort and an O(n²) similarity scan.

```julia
function beginner_part1(lines)
    left, right = [], []
    for line in lines
        p = split(line)
        push!(left, parse(Int, p[1])); push!(right, parse(Int, p[2]))
    end
    bubble_sort!(left); bubble_sort!(right)
    return sum(abs, left .- right)
end
```

On the seeded 500-line input it returns **97684** / **108276**, taking roughly **2.9 ms** with **~2600 allocations**. It is correct, and every answer below is checked against it.

## 2. Proposed blocks of code

An average developer — human or LLM — can usually think of several alternatives per step. Expand any block to see candidates AlgoDAG can compare. These are **reference signatures**, not standalone scripts: the runnable, verified bodies live in [`examples/example_aoc/example_aoc.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/example_aoc/example_aoc.jl), where each candidate is registered as a `ChoiceEdge`.

### Parsing two ways

```julia
# Reference signatures — full bodies in examples/example_aoc/example_aoc.jl
parse_split(lines)     # preallocated vectors + parse.(Int, split(line))
parse_manual(lines)    # codeunits + byte loop, no split, no intermediate strings
```

### Sorting five ways

```julia
# Reference signatures — helpers and full bodies in examples/example_aoc/example_aoc.jl
sort_builtin((l1, l2)) = (sort(l1), sort(l2))
function sort_inplace!((l1, l2))  # mutates=true
    sort!(l1)
    sort!(l2)
    return (l1, l2)
end
sort_merge((l1, l2))     = (mergesort(l1), mergesort(l2))     # hand-written
sort_quick((l1, l2))     = (quicksort!(copy(l1)), quicksort!(copy(l2)))
sort_insertion((l1, l2)) = (insertionsort!(copy(l1)), insertionsort!(copy(l2)))
```

### Part 1: three kernels

```julia
p1_broadcast((l1, l2)) = sum(abs.(l1 .- l2))      # allocates a temporary vector
p1_loop((l1, l2))      = sum(abs(l1[i] - l2[i]) for i in eachindex(l1, l2))  # @simd, 0 allocs
p1_zip((l1, l2))       = sum(((a, b),) -> abs(a - b), zip(l1, l2))
```

### Part 2: five paths over different representations

```julia
# Reference signatures — full bodies in examples/example_aoc/example_aoc.jl
# After sorting: histogram, run-length, or a direct zero-allocation scan.
hist_dict((l1, l2))        # Dict counts
hist_rle((l1, l2))         # Vector of (value, count) runs
p2_sorted_scan((l1, l2))   # two-pointer over sorted vectors, no histogram object

# Without sorting: count only the right column and walk the left column.
counts_right((l1, l2))     # returns (l1, Dict of right counts)
p2_left_counts((l1, c2))   # weighted sum
```

## 3. The DAG that makes them comparable

!!! note "Why separate nodes?"
    A node names a value *and* its representation. `:pairs` (unsorted) and `:sorted` are different nodes, so the DP can decide whether sorting pays off. `:hist_dict`, `:hist_rle` and `:left_counts` are different representations of the same logical quantity.

The graph below is the output of `to_mermaid(dag, res2)` after tuning the full DAG for `:part2`. Every labelled edge shows its measured time and its bytes plus allocation count; thick arrows are the winning path. Timings are machine-specific and use the units of the run that generated this block. Edges that only feed `:part1` are unlabelled because that tune benchmarks the `:part2` side only.

```mermaid
flowchart LR
    %% ==> marks edges in the winning path
    n1["lines"]
    n2["pairs"]
    n3["sorted"]
    n4["part1"]
    n5["hist_dict"]
    n6["hist_rle"]
    n7["part2"]
    n8["left_counts"]
    n2 -- "  4.6 μs   <br/>17.2 kB (6)" --> n8
    n3 -- "   9.0 μs   <br/>34.4 kB (12)" --> n5
    n3 -- "   3.4 μs   <br/>26.8 kB (16)" --> n6
    n3 --> n4
    n3 --> n4
    n3 --> n4
    n5 -- " 1.8 μs  <br/>0.0 B (0)" --> n7
    n8 -- " 1.1 μs  <br/>0.0 B (0)" --> n7
    n6 -- " 2.7 μs  <br/>0.0 B (0)" --> n7
    n3 == " 1.1 μs  <br/>0.0 B (0)" ==> n7
    n1 == "  3.8 μs  <br/>8.1 kB (6)" ==> n2
    n1 -- "    61.5 μs     <br/>109.7 kB (2.0 k)" --> n2
    n2 == "   3.0 μs   <br/>18.4 kB (16)" ==> n3
    n2 -- "   3.2 μs   <br/>18.8 kB (20)" --> n3
    n2 -- " 46.3 μs  <br/>8.1 kB (6)" --> n3
    n2 -- "    59.1 μs     <br/>382.0 kB (8.0 k)" --> n3
    n2 -- " 11.5 μs  <br/>8.1 kB (6)" --> n3
```

17 edges: two parsers, five sorters, three part-1 kernels, two histogram transitions and five part-2 kernels. The small `day00` example uses the same idea with nine edges and the classic AoC sample (answers 11 and 31).

## 4. LLM-intensive search

The search loop is deliberately mechanical:

1. Ask an LLM for several implementations of each transition, with the node names fixed by representation.
2. `tune_dag!` runs every alternative on `data/day00_test.txt` and throws if two disagree — naming the exact `EdgeId`, both values and both types.
3. Only then does Chairmarks time each edge, recording `.time`, `.allocs` and `.bytes`.
4. Dynamic programming picks the fastest path and computes a Pareto frontier over time and memory.
5. The winner is saved to a TOML plan and loaded into a `const CompiledPlan`, which runs as direct composition.

```bash
julia --project=. examples/example_aoc/example_aoc.jl # full search + report
julia --project=. examples/day00/day00.jl --tune  # small sample, write plans
make examples                                    # both, plus the other two examples
```

A rejected candidate is still useful: its measured time appears in the bottleneck table, which tells the next LLM iteration which edge to attack.

## 5. Final result

The example prints a **generated** Markdown report per part instead of a hand-written table. `report_markdown(res, beginner; dag)` reads time/allocations/bytes from the tuner result and the beginner Chairmarks sample, lists the winning `EdgeId`s, and appends the same Mermaid `flowchart` from [section 3](@ref "3. The DAG that makes them comparable"). Humans and LLM agents therefore read identical data, and the "before → after" numbers are never edited by hand.

One observed run of `julia --project=. examples/example_aoc/example_aoc.jl` produced this part 1 report; the winning edges are machine-specific and can differ between runs, so reproduce it rather than treating the excerpt as a promise:

````text
# Beginner vs tuned report

| | beginner | tuned |
|---|---:|---:|
| time (µs) | 2954.33 | 7.55 |
| allocations | 2618 | 26 |
| bytes | 103264 | 27584 |

Speedup: 391.2x faster

Winning edges: `parse_manual`, `sort_inplace!`, `p1_loop`
````

Part 2 follows the same shape with `p2_sorted_scan` as the last winning edge; both reports end with a `flowchart` whose thick arrows trace the chosen path. Timings are machine-specific.

In the run above, the winners parse bytes into preallocated `Int` vectors, sort those fresh vectors in place (`mutates=true`, whose measured cost now includes its deepcopy), and scan sorted data without building a histogram object; near-ties can instead select the built-in sorter or `p1_zip` on another machine. The Pareto frontier keeps lower-memory alternatives (using `sort_quick`) at roughly twice the time. Answers are verified against the beginner solution before the script prints them.

Inputs live in each example's `data/` directory and generated plans in `plans/`; paths resolve from `@__DIR__`. Plan TOMLs are machine-specific and gitignored.
