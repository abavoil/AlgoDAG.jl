# Roadmap — AlgoDAG.jl

This is a prioritization and design record, **not** the active backlog. Execution work is tracked in GitHub Issues with native issue statuses (`Backlog` → `Todo` → `In progress` → `In review` → `Done`), one issue per Draft PR; no Projects board or `agent-ready` label is used. See `CONTRIBUTING.md`.

Prioritization uses **AI-RICE** (see scoring below). Work moves through the native issue statuses `Backlog` → `Todo` → `In progress` → `In review` → `Done`; `In progress` is capped at 1–2 items and each must have a clear exit check.

**Score = (Impact × Confidence × Data Readiness) / Effort**
- Impact 1–5, Data Readiness 1–5 (5 = data in hand), Effort 1–5 (higher = costlier), Confidence 0.2–1.0.
- **Gates** before moving to DOING: **E**val exists · **B**aseline built first · **R**isk reviewed. All must be yes.
- **Reuse before building.** Before adding a helper, check Base, our current dependencies, and the registry prior art in `DEPS_NOTES.md`. Adopt existing code when it fits without a new dependency or a change in semantics; record it below when it was considered and rejected.

## Recurring tasks

Some work should return to TODO instead of staying DONE. Each recurring task has a period `P` (days) and a next-due date `D`:

- When `today > D`, the task becomes eligible to move to DOING. Gates and the WIP limit (≤ 2) still apply; being due is not an automatic promotion.
- On completion, set `D ← D + P` (repeat while `D ≤ today` to skip missed periods) and record the actual completion date. The task goes **back to TODO**, not to DONE.
- If a run is interrupted or cannot finish, return it to TODO **without** advancing `D`. It may be pulled forward deliberately — note why in the row.

| Recurring task | P (days) | Next due `D` | Last done | Notes |
|---|---|---|---|---|
| Re-run `make check` + self-tune; review bottleneck and Pareto drift | 7 | 2026-12-08 | 2026-12-01 | Weekly regression check |
| Re-score TODO (AI-RICE) and promote the next item | 7 | 2026-12-08 | 2026-12-01 | Weekly planning pass |
| Dependency / compat audit | 30 | 2026-12-31 | 2026-12-01 | Check compat bounds and CI Julia versions |

## TODO

| Task | I | C | DR | E | Score | Notes |
|---|---|---|---|---|---|---|
| Root README quickstart | 2 | 1.0 | 5 | 1 | 10.0 | Commands, example1 walkthrough, link to docs |
| Docs build job in CI + PR preview comment | 2 | 1.0 | 5 | 2 | 5.0 | Tests job already runs on 1.10 + latest |
| Widen JET coverage to saved plans in `example1` | 2 | 0.8 | 5 | 2 | 4.0 | Currently `@test_opt` covers the roundtrip plan |
| `emit_standalone` helper | 2 | 0.8 | 5 | 2 | 4.0 | Optional per guide |
| `Preferences.jl` compile-time baked plans | 2 | 0.5 | 5 | 3 | 1.7 | Optional; skip unless asked |
| Docs page: "Diagnosing slow or heavy edges" | 3 | 1.0 | 5 | 1 | 15.0 | Chairmarks vs `@code_warntype` vs `Profile`: what each answers and when |
| `to_mermaid(dag, res)` text exporter | 3 | 1.0 | 5 | 2 | 7.5 | CausalGraphs `views.jl` pattern: IOBuffer, sanitize ids, edge labels, plain `String`, no plot deps |
| Markdown/Mermaid DAG view with per-edge time + bytes | 3 | 1.0 | 5 | 2 | 7.5 | Build on `to_mermaid`; mark winning path and Pareto edges |
| `scripts/diagnose.jl`: `@code_warntype` / `@code_llvm` for one edge | 3 | 1.0 | 5 | 2 | 7.5 | Script only, not a runtime dep; complements existing `JET.@test_opt` |
| Pareto scatter (time vs bytes) as plain SVG or UnicodePlots | 2 | 0.8 | 5 | 3 | 2.7 | Opt-in script; the table in `TuneResult` already covers the text case |
| `Profile.@profile` + PProf report for slow tuning paths | 2 | 0.5 | 5 | 3 | 1.7 | Only useful for ms+ work; microsecond edges are better served by Chairmarks |
| GraphMakie/NetworkLayout interactive DAG plot | 2 | 0.5 | 5 | 5 | 1.0 | Likely out of scope for core: heavy deps and compile latency |
| `DagDiagram` value type carrying Mermaid source + validated theme | 2 | 1.0 | 5 | 2 | 5.0 | MermaidSlate pattern: diagram as an ordinary value; same source in prose and computed cells |
| Opt-in diagnostics config for `@code_warntype` / profiling scripts | 2 | 1.0 | 5 | 2 | 5.0 | Kaimon pattern: advanced tools gated off the default surface, enabled per project |
| Baseline timings + delta in bottleneck table | 2 | 1.0 | 5 | 2 | 5.0 | SlateBench pattern: store a baseline in the plan TOML and show drift per edge |
| Render computed DAG diagrams in Vitepress docs | 2 | 0.8 | 5 | 3 | 2.7 | DocumenterSlate pattern; optional once `to_mermaid` exists |
| Strict node-declared representation mode (deferred) | 3 | 0.5 | 5 | 4 | 1.9 | `set_repr!(dag, node; type=...)` + `equivalence=:strict`; explicit convert or reject |
| Designate a canonical edge per node (deferred) | 2 | 0.8 | 5 | 3 | 2.7 | Current canonical value is the first edge in topological order |
| Optional verification on real input | 2 | 0.8 | 5 | 3 | 2.7 | `verify_on=:real|:both`; catches float drift the sample misses |
| Evaluate `Graphs.bfs_tree` for reachability helpers | 2 | 1.0 | 5 | 2 | 5.0 | Replace `_reachable_from`/`_can_reach` only if it simplifies and does not regress timings |
| Evaluate `Graphs.dijkstra_shortest_paths` for the DP | 1 | 0.8 | 5 | 3 | 1.3 | Likely reject: needs weight plumbing and vertex→edge mapping; our DP is O(V+E) |

## Scope: visualization and diagnostics

**In scope (cheap, high signal).** A text view of the DAG — Mermaid on a markdown page, with edge labels showing time/bytes and the winning path marked — is presentation of data `TuneResult` already holds, so it adds no new measurement machinery and is useful to both humans and LLM agents. A docs page explaining which tool answers which question is similarly cheap and prevents misuse.

**Out of scope for the core package (keep as optional scripts).** `@code_warntype`, `@code_llvm`, `Profile`, Cthulhu and PProf are developer tools, not package functionality: adding them as dependencies would bloat `Project.toml` and slow precompilation, their output is Julia-version-specific and brittle to assert in CI, and sampling profilers cannot reliably resolve the ~microsecond edges this package benchmarks. `JET.@test_opt` is already the automatable, CI-safe form of type-stability checking, and Chairmarks already identifies *which* edge is slow or allocating. Interactive plotting (GraphMakie/Makie) adds a large dependency and high time-to-first-plot for a competitive-programming helper; a dependency-free SVG or markdown view covers the same decision-making need. Revisit only if a real workflow is blocked by the missing plot.

## Reuse candidates considered

| What we wrote | Existing option | Decision |
|---|---|---|
| `semantic_equal` | `IsApprox.jl`, `StructEquality.jl`, Base `isapprox` | Keep ours: dependency-free, elementwise, explicit Bool/NaN/missing rules. `IsApprox` is more general but matrix/predicate-oriented and would add a dependency for ~30 lines. |
| DAG shortest-path DP | `Graphs.dijkstra_shortest_paths` | Keep ours for now (TODO above): Dijkstra needs a weight source and a vertex→edge mapping; our DP is O(V+E) and tracks edge ids directly. |
| Reachability helpers | `Graphs.bfs_tree`, `Graphs.has_path` | Open TODO: both can work on the `_graph` we already build; adopt only if simpler and no timing regression. |
| `CompiledPlan` tuple + `Base.tail` | `RuntimeGeneratedFunctions`, `FunctionWrappers`, `Unrolled` | Keep ours: plain dispatch is type-stable and needs no dependency. |
| Bottleneck table + TOML plan | `LinearSolveAutotune` results/plots | Different domain; borrow ideas (Preferences, plotting), not the package. |
| Aqua/JET/format/docs gates | `Aqua`, `JET`, `JuliaFormatter`, `DocumenterVitepress` | Already reused — no reimplementation. |

## DOING

- **Bake the self-tune winner into package internals.** `scripts/self_tune.jl` currently saves and validates a plan but the package still calls its original topo/DP/backtrack code. Exit: `scripts/self_tune.jl`'s winning plan is actually used by `tune!` (with a fallback), and all gates still pass.

## DONE

- **v0.1.0 — working prototype.** `Project.toml` with compat + test extras, `src` module, `ChoiceDAG`/`add_edge!`/`is_acyclic`, `tune!` with verification and structured `TuneResult`, `measure_edge` function barrier, DAG shortest-path DP, TOML persistence, `compile_plan`/`load_plan`, `JET.@test_opt` + Aqua + docstrings. `Pkg.test()` passes 32 tests.
- **example1 folder.** Deliberately slow beginner first iteration (untyped vectors, bubble sort, O(n²) scan), then a general DAG over `:lines → :pairs → :sorted → {part1, hist_dict/hist_rle} → {part1, part2}` with hand-written mergesort, quicksort, insertion sort, dict and run-length histograms, and three part-1 implementations. Reports the optimal paths and verified answers (11/13 on the fixture).
- **Regenerated random data.** `examples/day00/data/day00.txt` (200 lines, seed 42) and `examples/example_aoc/data.jl` generating deterministic real/test inputs with an overlapping test fixture.
- **Docs.** DocumenterVitepress site with a dedicated **Example** tab and a time-vs-memory section; builds to `docs/build/1`.
- **LLM-facing docs.** `docs/src/for_ai_agents.md` and `DEPS_NOTES.md` (Chairmarks/Graphs/TOML contracts, performance rules, verification gates); `examples/example_aoc/README.jl` and `examples/example_aoc/AGENTS.jl`.
- **Use-case and equivalence design.** `docs/src/usecases.md`, `docs/src/guarantees.md`, and `docs/superpowers/specs/2026-12-01-equivalence-and-usecases-design.md`.
- **Semantic equivalence implemented.** `src/equivalence.jl` (`semantic_equal`, recursive over arrays/tuples/named tuples/dicts/sets, float tolerance, NaN/missing, Bool≠number); `tune!` gained `equivalent`, `rtol`, `atol`, `type_warning` keywords and errors that name the edge, both values/types and tolerance; edge-case tests added. Strict node-declared representation remains deferred.
- **Two more examples.** `examples/mixed_precision/` (8-edge Float32/Float64 DAG, tolerance-based verification, type warnings, Pareto) and `examples/self_tuning/` (application tunes its own frequency counter; documents that verified losers stay in the source file and the TOML records winner + all timings). Both added to `make check`.
- **Examples cleanup.** One self-contained folder per example under `examples/`; root `data/` and `plans/` removed. Generated plan TOMLs are gitignored with `.gitkeep` placeholders; `day00.jl` tunes automatically when its plan is missing. `examples/README.md` documents the conventions.
- **example1 optimized and showcased.** 17 edges now include in-place sorting (`mutates=true`), an allocation-free sorted scan for part 2, and a no-sort counts path. Winners: `[:parse_manual, :sort_inplace!, :p1_loop]` and `[:parse_manual, :sort_inplace!, :p2_sorted_scan]`; ~461× and ~339× faster than the beginner version with 16 allocations. The script ends with a verified before/after report, and `docs/src/example.md` records the results.
- **v0.2.0 — self-application.** `scripts/self_tune.jl` tunes AlgoDAG's own topo-sort / DP / backtrack alternatives and saves `scripts/plans/self_tune.toml`; winning path is e.g. `[:topo_idx, :dp_array, :backtrack]`. `Makefile` (`make check`) and `scripts/release.sh` re-run self-tuning on every release.
- **v0.3.0 — memory + Pareto.** Chairmarks `.allocs`/`.bytes` recorded per edge, Pareto frontier over `(time, bytes)` in `TuneResult` and plan TOML, `best_plan(; criterion=:time|:memory|:pareto)` with fastest as default, and Pareto reporting in `example1`.

## Acceptance checks

1. `make check` passes: `Pkg.test()` (including Aqua and JET), docs build, example1, self-tune.
2. `@b PLAN($real_lines)` matches the beginner solution with no extra allocations beyond the plan's measured bytes.
3. `mutates=true` edges are timed with fresh `deepcopy`; real execution does not corrupt the input.
4. Every release is tagged and published after all gates pass.
