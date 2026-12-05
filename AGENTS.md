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

## Workflow (agentic)

- GitHub Issues are the source of truth. `ROADMAP.md` is a design/prioritization record, not the live board. Use GitHub's native issue status field; no Projects board is needed.
- Native statuses: `Backlog` → `Todo` → `In progress` → `In review` → `Done`.
  - `Backlog`: unrefined; agents do not touch it. Open one whenever something odd turns up — a bug, surprising behaviour, a suspicious shortcut or a docs gap. Give it a rough description, native status `Backlog`, and a provisional `[P<rough>?]` title prefix (e.g. `[P8?]`) where the number is a first-glance AI-RICE estimate. Later investigation replaces the `?` with a concrete score, adds outcome/evidence/runnable acceptance criteria and moves it to `Todo`.
  - `Todo`: scored with AI-RICE and agent-ready (one outcome, file hints, runnable acceptance criteria, no external setup).
  - `In progress`: a branch and Draft PR exist. WIP limit 1–2 per agent.
  - `In review`: gates green, awaiting a human. WIP limit 2–3 per reviewer.
  - `Done`: merged to `main` and verified.
- One issue → one short-lived branch (`agent/issue-N-short-name`) → one Draft PR with `Closes #N`. Never push to `main` directly.
- Agents must COMMIT ALL WORK before finishing — never leave uncommitted changes or untracked files behind.
- Work in your own independent worktree under `.worktrees/` at the repo root (e.g. `git worktree add -b agent/issue-N-short-name .worktrees/issue-N-short-name main`). If you created worktrees in another temporary directory, move all of them into `.worktrees/`. That directory is excluded locally via `.git/info/exclude` — not `.gitignore`. Paths outside the workspace root cause tool-permission prompts.
- PR titles use Conventional Commits (`feat:`, `fix:`, `feat!:`, `docs:`, `test:`, `ci:`, `chore:`); a PR title linter enforces it, and squash-and-merge makes the title the commit message on `main`.
- Never edit a changelog in a feature PR. Release notes are generated from PR metadata using `.github/release.yml`; add a three-bullet TL;DR with benchmark impact when publishing a release.
- Keep diffs small (~200–300 lines). Every fix or feature must add a test that fails without the change (pure docs wording excepted); no untested behaviour change ships. Commit that acceptance check first, then the implementation.
- Put any task checklist inside the draft PR description; do not commit a `plan.md` or `tasks.md` to the repo.
- Run `make check` before marking a PR ready. Cheap CI runs on draft pushes; the Julia matrix runs only when ready.
- Do not edit `.github/workflows/`, security config, or dependency manifests without explicit human approval. Never commit secrets.
- Releases only after gates pass on `main`; `make release VERSION=x.y.z` re-runs self-tuning, tags and publishes.

## Prioritization (AI-RICE)

Every `Todo` issue is scored; **Priority = Impact × Confidence × Data Readiness / Effort**. Highest score goes first once the gates below pass. Prefix every issue title with its score as `[P<value>]`, e.g. `[P7.5] [Agent] Add Mermaid DAG view`, and update the prefix if the score changes.

- **Business Impact (1–5):** how much the change improves this package's job — turning candidate implementations into a verified, zero-overhead plan. 5 = removes a real blocker for LLM-driven solving (verification, plan loading); 1 = cosmetic output or docs polish.
- **Technical Confidence (0.2–1.0):** how sure we are an agent can deliver it here. 1.0 = a pattern already used in this repo (`Graphs`, `Chairmarks`, `TOML`); 0.5 = needs new API design or cross-file plumbing (e.g. storing `dag` on `TuneResult`); 0.2 = research (generic Pareto solver, interactive DAG UI).
- **Data Readiness (1–5):** are inputs and fixtures already present? 5 = example data and test inputs under `examples/`; 3 = a fixture must be generated; 1 = external data or secrets needed. If it is 1, open a data-prep issue first and do **not** promote this one.
- **Effort and Cost (1–5):** engineering time plus compute. Benchmarking-heavy changes cost more because `tune!` runs Chairmarks on every edge; new dependencies and docs-rendering work cost more too.
- Gates before `Todo`: a runnable eval exists (a test or `@b` comparison), a baseline exists (current example output), and no unhandled risk (security, new dependency, representation drift).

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
