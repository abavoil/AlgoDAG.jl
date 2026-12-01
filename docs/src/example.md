# Examples

Every example is a self-contained folder under `examples/`: `<name>/<name>.jl`, an optional `data/` folder of inputs, and an optional `plans/` folder of saved plans. Scripts resolve those paths from `@__DIR__`, so every command below runs from the repository root.

- [Day 1 sample (`day00`)](example_day00.md) — a small Advent of Code-style sample, `--tune`, answers 11/31.
- [Full showcase (`example1`)](example_example1.md) — the 17-edge DAG, winning paths and measured speedups.
- [Mixed precision](example_mixed_precision.md) — Float32/Float64 tolerance verification, type-drift warnings and Pareto time-vs-memory choices.
- [Application self-tuning](example_self_tuning.md) — an application tuning its own frequency counter, and why verified losers stay in the source file.

Inputs live in each example's `data/` directory and generated plans in its `plans/` directory; a `plans/` folder starts with a `.gitkeep`. Plan TOMLs are machine-specific and gitignored — each example tunes automatically when its plan is missing.

For the layout conventions and the full folder tree, see [`examples/README.md`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/README.md). For the stories behind the API, see [Use cases](usecases.md).
