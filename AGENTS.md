# AlgoDAG.jl

Julia package for turning a DAG of alternative implementations into a verified, benchmarked, zero-overhead execution plan. Docs: <https://abavoil.github.io/AlgoDAG.jl/>.

## Commands

- Setup: `julia --project=. -e 'using Pkg; Pkg.instantiate()'`
- Tests: `julia --project=. -e 'using Pkg; Pkg.test()'`
- All gates + self-tuning: `make check`
- Example: `julia --project=. examples/example_aoc/example_aoc.jl`
- Docs: `julia --project=docs docs/make.jl` → `docs/build/1`
- Release: `make release VERSION=x.y.z`
- Always run with `--project`.

## Agent skills

- Use `worktree-orchestrator` to execute scored `Todo` issues through `In review`: isolated worktrees, TDD two-commit flow, `make check` gates, adversarial review, and Draft-to-Ready PR handoff.
- Use `write-issue` to file new issues and to refine `Backlog` issues and score/reprioritize `Todo` issues: evidence-based AI-RICE, agent-ready gates, and `Backlog → Todo` promotion.
- Use `algodag-maintenance` for full read-only maintenance, quality, or performance sweeps and pre-release audits, wrapping generic `julia-maintenance` audit skills with AlgoDAG-specific commands and gates.

GitHub Issues and their native statuses remain the source of truth; `ROADMAP.md` is only a design/prioritization record. Never commit `TODO.md`, `plan.md`, `tasks.md`, or changelog edits. Release notes come from PR metadata via `.github/release.yml`; add a three-bullet TL;DR with benchmark impact when publishing. Releases only after gates pass on `main`; `make release VERSION=x.y.z` re-runs self-tuning, tags and publishes.

## Architecture

- **State-aware nodes**: a node is `(value, representation)`. Keep `:pairs` (unsorted) and `:sorted` separate — collapsing them breaks DP optimal substructure.
- **Layout**: `src/AlgoDAG.jl` (exports), `src/graph.jl`, `src/equivalence.jl`, `src/tune.jl`, `src/compile.jl`, `src/visualize.jl` (Mermaid rendering), `src/report.jl` (markdown reports), `test/runtests.jl`, `examples/<name>/` (one folder per example, with its own `data/` and `plans/`), `scripts/plans/`. See `examples/README.md`.
- **Deps**: Chairmarks, Graphs, TOML (stdlib). Manage with `Pkg`; never hand-edit manifests. `Manifest.toml` is gitignored — `Pkg` resolves per Julia version. Test extras: Aqua, JET, Test (stdlib).

## Hard boundaries

- **Benchmark through a function barrier**: `measure_edge(fn::F, x::X; ...) where {F,X}`. Never call `edge.fn(x)` inside a generic timing loop; `Chairmarks.@b` `.time` is seconds and also exposes `.allocs`/`.bytes`.
- **`mutates=true`** edges need a fresh `deepcopy` per eval; keep the flag accurate.
- **Zero overhead** = concrete `CompiledPlan{Tuple}` unrolled with `@inline _run_plan(Base.tail(funcs), first(funcs)(x))`, bound to a `const`. Never loop over `Vector{Function}`.
- **Edge IDs are unique** (plans serialize by id); reject duplicates in `add_edge!`. DAG must be acyclic (`Graphs.is_cyclic`); tune only nodes reachable from `start` that can reach `target`.
- **Verification contract**: alternatives at a node must be *semantically equal* on `test_input` (`semantic_equal`: `1 == 1.0 == 1//1`, float `rtol`/`atol`, recursive containers, `Bool`≠number, NaN/missing). Errors name the edge, both values and types. Equal values of different types only warn (`type_warning`). Strict node-declared representation is deferred.
- Day-1 data files are inputs, not generated; they must exist before tuning.

## Gotchas

- A user `startup.jl` loading BenchmarkTools/Graphs makes `add_edge!` ambiguous in scripts — qualify as `AlgoDAG.add_edge!`. Use `tune_dag!` unqualified; legacy `AlgoDAG.tune!` is a deprecated alias.
- Julia 1.13 uses `[sources]` for path deps, not a `{path=...}` table in `[deps]`.
- Formatting runs through `make fmt` / `make fmt-check` (a gitignored scratch env), never through a test extra.
- Registry prior art is in `DEPS_NOTES.md` (`LinearSolveAutotune`, `IsApprox`, `StructEquality`); check it before adding overlapping features.
