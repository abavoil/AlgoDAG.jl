# Examples

Every example is a self-contained folder under `examples/`: `<name>/<name>.jl`, an optional `data/` folder of inputs, and an optional `plans/` folder of generated plans. Scripts resolve paths from `@__DIR__`, so every command runs from the repository root.

- [Advent of Code](example_aoc.md) — the Day 1 sample and the full 17-edge showcase with measured speedups.
- [Mixed precision](example_mixed_precision.md) — Float32/Float64 tolerance verification, type-drift warnings and Pareto time-vs-memory choices.
- [Self tuning of AlgoDAG.jl](example_self_tuning.md) — an application tuning its own hot helper, and why verified losers stay in the source file.

After tuning, `to_mermaid(dag, res)` renders the searched DAG as a Mermaid `flowchart`. Each edge label carries the measured time and bytes/allocations, and thick arrows mark the winning path:

```julia
res = AlgoDAG.tune_dag!(dag, :part2, lines; test_input = sample)
println(AlgoDAG.to_mermaid(dag, res))
```

The [Advent of Code page](example_aoc.md#3-the-dag-that-makes-them-comparable) shows the generated graph for its 17-edge DAG.

Inputs live in each example's `data/` directory and generated plans in `plans/`; a `plans/` folder starts with a `.gitkeep`. Plan TOMLs are machine-specific and gitignored — each example tunes automatically when its plan is missing.

For the layout conventions and the full folder tree, see [`examples/README.md`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/README.md). The user stories are on [Home](index.md#use-cases); the equality contract is on [Guarantees](guarantees.md).
