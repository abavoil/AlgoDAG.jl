# Example

The Day 1 example in [`examples/day00.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/day00.jl) defines several alternative implementations for each step of an Advent of Code-style problem, assembles them into a `ChoiceDAG`, and tunes a saved plan for each part.

## The DAG

```text
:lines ──parse──▶ :vecs ──sort──▶ :sorted_vecs ──part1──▶ :part1
                   └────────────────────────────▶ :part2
```

Two parses (`parse_split`, `parse_manual`), two sorts (`sort_std`, in-place `sort_inplace!`), two part-1 implementations, and three part-2 implementations. The two-pointer part-2 implementation runs only on sorted data, which is why `:vecs` and `:sorted_vecs` are separate nodes.

## Assembling the graph

```julia
dag = ChoiceDAG(:lines)
add_edge!(dag, :parse_split,   :lines,       :vecs,        parse_split)
add_edge!(dag, :parse_manual,  :lines,       :vecs,        parse_manual)
add_edge!(dag, :sort_std,      :vecs,        :sorted_vecs, sort_std)
add_edge!(dag, :sort_inplace!, :vecs,        :sorted_vecs, sort_inplace!; mutates=true)
add_edge!(dag, :p1_broadcast,  :sorted_vecs, :part1,       p1_broadcast)
add_edge!(dag, :p1_loop,       :sorted_vecs, :part1,       p1_loop)
add_edge!(dag, :p2_naive,      :vecs,        :part2,       p2_naive)
add_edge!(dag, :p2_dict,       :vecs,        :part2,       p2_dict)
add_edge!(dag, :p2_twoptr,     :sorted_vecs, :part2,       p2_two_pointer)
```

## Tune and execute

```bash
julia --project examples/day00.jl --tune   # writes plans/day00_part1.toml, plans/day00_part2.toml
julia --project examples/day00.jl          # loads and runs the saved plans
```

`--tune` requires `tune!` and `load_plan`, which are the current prototype work item in `ROADMAP.md`. The candidate implementations and DAG assembly above are already present in `examples/day00.jl`.

The sample input is `data/day00_test.txt` (expected answers 11 and 31). `data/day00.txt` is a deterministic stand-in for real problem input; replace it with your own input before tuning.
