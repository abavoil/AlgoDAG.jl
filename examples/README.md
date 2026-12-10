# Examples

Every example is a self-contained folder under `examples/`:

```
examples/
  README.md          # this file
  day00/             # Advent of Code-style Day 1 sample
  example_aoc/       # the full 17-edge showcase
  mixed_precision/   # Float32/Float64 alternatives, tolerance and type warnings
  self_tuning/       # an application that tunes its own hot helper
```

## Conventions

- **One folder per example:** `<name>/<name>.jl`, plus optional `data/` and `plans/` subfolders.
- **Inputs stay with the example; plans are generated there.** Files the example reads live in its `data/` directory; plans it writes live in its `plans/` directory. Nothing reads from — or writes to — a root-level `data/` or `plans/`.
- **Resolve paths from `@__DIR__`.** Every script uses `joinpath(@__DIR__, ...)` for its data and plan files, so it runs from the repository root with `julia --project=. examples/<name>/<name>.jl`.
- **Qualify `AlgoDAG` API calls** in standalone scripts (`AlgoDAG.add_edge!`, `AlgoDAG.load_plan`, ...): a user's `startup.jl` may load BenchmarkTools/Graphs and make the unqualified exports ambiguous. Use `tune_dag!` for tuning; the old `AlgoDAG.tune!` is a deprecated alias.
- **Per-example documentation:** a folder may carry its own `README.jl` / `AGENTS.jl` document files. Run them with `julia --project=. <path>` to print their text.

Saved plan TOMLs are **generated, not tracked**: they are machine-specific and would churn on every run. Each `plans/` folder keeps a `.gitkeep`; an example tunes automatically when its plan is missing, or you can force it with `--tune` / `make <example>`.

## The examples

| Folder | Script | Highlights |
|---|---|---|
| `day00/` | `day00/day00.jl` | Two parsers, two sorters, two part-1 kernels, three part-2 kernels. Run with `--tune` to verify and save both plans, then load them as `const` plans. Inputs in `data/`. |
| `example_aoc/` | `example_aoc/example_aoc.jl` | Full showcase: slow beginner baseline, then a 17-edge DAG over parsing, sorting and counting alternatives; bottleneck tables, Pareto frontier and before/after speedup. `data.jl` regenerates `data/data.txt` and `data/data_test.txt` into `data/`. README.jl / AGENTS.jl document the folder. |
| `mixed_precision/` | `mixed_precision/mixed_precision.jl` | Float32 and Float64 kernels agree within `rtol`/`atol` but keep distinct representations; `type_warning=:warn` reports the type drift. |
| `self_tuning/` | `self_tuning/self_tuning.jl` | An application tunes its own frequency-counting helper and explains why verified alternatives stay in the source file while the plan TOML records winner plus all timings. |

## Running from the repository root

```bash
make day00                 # tune, save and load day00 plans
make example_aoc           # full showcase
make mixed-precision       # mixed-precision example
make self-tuning-example   # self-tuning application
make examples              # all four
```

`make check` runs every example along with the tests, docs build and self-tuning script (which writes `scripts/plans/self_tune.toml`).
