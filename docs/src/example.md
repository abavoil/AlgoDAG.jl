# Example

The full showcase is [`example1/example1.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/example1/example1.jl): a deliberately slow beginner solution, then a general DAG of alternatives that is verified, benchmarked and reduced to one optimal path per part.

## The DAG

```text
:lines ──parse──▶ :pairs ──sort──▶ :sorted ──┬─▶ :part1
                    │                       └─▶ :part2 (sorted scan)
                    ├─▶ :hist_dict ─▶ :part2 (dict dot product)
                    ├─▶ :hist_rle  ─▶ :part2 (two-pointer)
                    └─▶ :left_counts ─▶ :part2 (no sort at all)
```

17 edges: two parsers, five sorters (builtin, in-place, mergesort, quicksort, insertion), three part-1 kernels, and five part-2 paths. Keeping `:pairs` and `:sorted` separate lets the DP choose whether to pay for sorting; the `:left_counts` path skips sorting entirely for part 2.

## Tune and execute

```bash
julia --project=. example1/example1.jl
```

The script tunes both targets, prints the bottleneck table and Pareto frontier for each, saves `plans/example1_part{1,2}.toml`, then loads the winners into `const` plans and verifies them against the beginner solution.

## What the tuner picked

With the seeded 500-line input:

| | beginner | tuned path | tuned time | speedup |
|---|---|---|---|---|
| part 1 | ~2.94 ms, 2618 allocs | `[:parse_manual, :sort_inplace!, :p1_loop]` | ~6–7 µs, 16 allocs | ~400–500× |
| part 2 | ~2.49 ms, 1987 allocs | `[:parse_manual, :sort_inplace!, :p2_sorted_scan]` | ~7–8 µs, 16 allocs | ~300–350× |

The winning edges share a theme: parse bytes directly into preallocated `Int` vectors, sort those fresh vectors in place (`mutates=true`), and scan sorted data without building a histogram object. The Pareto frontier also keeps lower-memory alternatives (using `sort_quick`) at roughly twice the time.

The older [`examples/day00.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/day00.jl) uses the original Day 1 sample (answers 11/31) and supports `--tune` explicitly.
