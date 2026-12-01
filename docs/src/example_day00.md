# Day 1 sample (`day00`)

> **User story:** As a competitive programmer, I want to write a few candidate implementations for each step and have the machine prove they agree on the sample before picking the fastest, so that I can reuse the winner tomorrow without re-timing. (From [Use cases](usecases.md), story 1.)

The [`examples/day00/day00.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/day00/day00.jl) example is the smallest complete workflow: a classic Advent of Code Day 1 "distance and similarity" sample with answers **11** and **31**. It is the quickest place to see verification, timing and plan persistence without the extra machinery of the full showcase.

## What it demonstrates

- A small DAG: two parsers (broadcast `split` vs. manual byte scan), two sorters (copying `sort` vs. in-place `sort!` with `mutates=true`), and three kernels feeding `:part1` and `:part2`.
- `:vecs` (unsorted) and `:sorted_vecs` (sorted) are separate nodes, so the DP can decide whether sorting pays off — the two-pointer part-2 path uses the sorted representation, while the naive and dict paths do not.
- `--tune` verifies every alternative against `examples/day00/data/day00_test.txt` (expected answers 11 and 31), times them on `examples/day00/data/day00.txt`, and writes `examples/day00/plans/day00_part1.toml` and `examples/day00/plans/day00_part2.toml`.
- Without `--tune`, the saved plans are loaded into `const` plans and benchmarked with Chairmarks. If they are missing, the script tunes first; the `plans/` folder starts empty (tracked with `.gitkeep`) and is filled on the first run.

## Run it from the repository root

```bash
julia --project=. examples/day00/day00.jl --tune
julia --project=. examples/day00/day00.jl
make day00                    # tune, save and load in one step
```

Inputs live in `examples/day00/data/` and generated plans in `examples/day00/plans/`; the script resolves both from `@__DIR__`, so these commands work from anywhere.
