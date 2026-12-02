# Advent of Code

> **User story:** As a competitive programmer or an LLM agent, I want a few candidate implementations per step, the machine to prove they agree on the sample, and the fastest verified combination to be saved — so that I can trust the answer and rerun it later without re-tuning. (See [Use cases on Home](index.md#use-cases).)

Two examples cover the same Advent of Code Day 1 problem: a small complete workflow and a fully optimized showcase. They share the same node model, so read the first for the API and the second for what optimization looks like.

## The small workflow (`day00`)

[`examples/day00/day00.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/day00/day00.jl) is the classic "distance and similarity" sample with answers **11** and **31**. It has two parsers (broadcast `split` vs. manual byte scan), two sorters (copying `sort` vs. in-place `sort!` with `mutates=true`), and three kernels feeding `:part1` and `:part2`. `:vecs` and `:sorted_vecs` are separate nodes, so the DP can decide whether sorting pays off.

```bash
julia --project=. examples/day00/day00.jl --tune
julia --project=. examples/day00/day00.jl
make day00
```

`--tune` verifies every alternative against `examples/day00/data/day00_test.txt` and times them on `examples/day00/data/day00.txt`. If plans are missing the script tunes automatically; generated plans live in `examples/day00/plans/`.

## The full showcase (`example1`)

[`examples/example1/example1.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/example1/example1.jl) keeps a deliberately slow beginner solution (untyped vectors, bubble sort, O(n²) scan) as the "before" picture, then builds 17 verified alternative edges: two parsers, five sorters, three part-1 kernels and five part-2 paths.

```text
:lines ──parse──▶ :pairs ──sort──▶ :sorted ──┬─▶ :part1
                    │                       └─▶ :part2 (sorted scan)
                    ├─▶ :hist_dict ─▶ :part2 (dict dot product)
                    ├─▶ :hist_rle  ─▶ :part2 (two-pointer)
                    └─▶ :left_counts ─▶ :part2 (no sort at all)
```

```bash
julia --project=. examples/example1/example1.jl
make example1
```

The script prints a bottleneck table and Pareto frontier for each part, saves plans in `examples/example1/plans/`, loads the winners into `const` plans, and verifies them against the beginner solution. `examples/example1/README.jl` and `examples/example1/AGENTS.jl` document the folder; `examples/example1/data.jl` regenerates its inputs.

## What the tuner picked

With the seeded 500-line input in `example1`:

| | beginner | tuned path | tuned time | speedup |
|---|---|---|---|---|
| part 1 | ~2.94 ms, 2618 allocs | `[:parse_manual, :sort_inplace!, :p1_loop]` | ~6–7 µs, 16 allocs | ~400–500× |
| part 2 | ~2.49 ms, 1987 allocs | `[:parse_manual, :sort_inplace!, :p2_sorted_scan]` | ~7–8 µs, 16 allocs | ~300–350× |

The winners parse bytes into preallocated `Int` vectors, sort those fresh vectors in place (`mutates=true`), and scan sorted data without building a histogram object. The Pareto frontier keeps lower-memory alternatives (using `sort_quick`) at roughly twice the time.

Inputs live in each example's `data/` directory and generated plans in `plans/`; paths resolve from `@__DIR__`. Plan TOMLs are machine-specific and gitignored.
