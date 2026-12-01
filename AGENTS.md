# AlgoDAG.jl

Julia package for turning a DAG of alternative implementations into a verified, benchmarked, zero-overhead execution plan. Docs: <https://abavoil.github.io/AlgoDAG.jl/>.

## Commands

- Setup: `julia --project=. -e 'using Pkg; Pkg.instantiate()'`
- Tests: `julia --project=. -e 'using Pkg; Pkg.test()'`
- All gates + self-tuning: `make check`
- Example: `julia --project=. examples/example1/example1.jl`
- Docs: `julia --project=docs docs/make.jl` → `docs/build/1`
- Release: `make release VERSION=x.y.z`
- Always run with `--project`.

## Workflow (agentic)

- GitHub Issues are the source of truth for active work. `ROADMAP.md` is a prioritization/design record, not the live board.
- One issue → one short-lived branch (`agent/issue-N-short-name`) → one **Draft PR** with `Closes #N`. Never push to `main` directly.
- Pick issues labeled `agent-ready`: one outcome, file hints, runnable acceptance criteria, no external setup. If an issue lacks these, ask before starting.
- Keep diffs small (~200–300 lines). Commit the acceptance check first, then the implementation.
- Put any task checklist inside the draft PR description; do not commit a `plan.md` or `tasks.md` to the repo.
- Run `make check` before marking a PR ready. Cheap CI runs on draft pushes; the Julia matrix runs only when ready.
- Agents may propose, never approve or merge. A human reviews and squashes. If the reviewer cannot explain the change in plain English, it does not ship.
- Do not edit `.github/workflows/`, security config, or dependency manifests without explicit human approval. Never commit secrets.
- Releases only after gates pass on `main`; `make release VERSION=x.y.z` re-runs self-tuning, tags and publishes.

## Architecture

- **State-aware nodes**: a node is `(value, representation)`. Keep `:pairs` (unsorted) and `:sorted` separate — collapsing them breaks DP optimal substructure.
- **Layout**: `src/AlgoDAG.jl` (exports), `src/graph.jl`, `src/equivalence.jl`, `src/tune.jl`, `src/compile.jl`, `test/runtests.jl`, `examples/<name>/` (one folder per example, with its own `data/` and `plans/`), `scripts/plans/`. See `examples/README.md`.
- **Deps**: Chairmarks, Graphs, Preferences (unused), TOML + Test (stdlib). Manage with `Pkg`; never hand-edit manifests. `Manifest.toml` is gitignored — `Pkg` resolves per Julia version. Test extras: Aqua, JET, JuliaFormatter.

## Hard boundaries

- **Benchmark through a function barrier**: `measure_edge(fn::F, x::X; ...) where {F,X}`. Never call `edge.fn(x)` inside a generic timing loop; `Chairmarks.@b` `.time` is seconds and also exposes `.allocs`/`.bytes`.
- **`mutates=true`** edges need a fresh `deepcopy` per eval and `evals=1`; keep the flag accurate.
- **Zero overhead** = concrete `CompiledPlan{Tuple}` unrolled with `@inline _run_plan(Base.tail(funcs), first(funcs)(x))`, bound to a `const`. Never loop over `Vector{Function}`.
- **Edge IDs are unique** (plans serialize by id); reject duplicates in `add_edge!`. DAG must be acyclic (`Graphs.is_cyclic`); tune only nodes reachable from `start` that can reach `target`.
- **Verification contract**: alternatives at a node must be *semantically equal* on `test_input` (`semantic_equal`: `1 == 1.0 == 1//1`, float `rtol`/`atol`, recursive containers, `Bool`≠number, NaN/missing). Errors name the edge, both values and types. Equal values of different types only warn (`type_warning`). Strict node-declared representation is deferred.
- Day-1 data files are inputs, not generated; they must exist before tuning.

## Gotchas

- A user `startup.jl` loading BenchmarkTools/Graphs makes `tune!`/`add_edge!` ambiguous in scripts — qualify as `AlgoDAG.tune!` / `AlgoDAG.add_edge!`.
- Julia 1.13 uses `[sources]` for path deps, not a `{path=...}` table in `[deps]`.
- `JuliaFormatter` is a test extra; activate a temp env or `Pkg.add("JuliaFormatter")` before formatting.
- Registry prior art is in `DEPS_NOTES.md` (`LinearSolveAutotune`, `IsApprox`, `StructEquality`); check it before adding overlapping features.
