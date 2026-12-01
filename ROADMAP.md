# Roadmap — AlgoDAG.jl

Prioritization uses **AI-RICE** (see scoring below). `TODO → DOING → DONE` board; DOING is capped at 1–2 items and each must have a clear exit check.

**Score = (Impact × Confidence × Data Readiness) / Effort**
- Impact 1–5, Data Readiness 1–5 (5 = data in hand), Effort 1–5 (higher = costlier), Confidence 0.2–1.0.
- **Gates** before moving to DOING: **E**val exists · **B**aseline built first · **R**isk reviewed. All must be yes.

## TODO

| Task | I | C | DR | E | Score | Notes |
|---|---|---|---|---|---|---|
| Root README quickstart | 2 | 1.0 | 5 | 1 | 10.0 | Commands, example1 walkthrough, link to docs |
| Verify `examples/day00.jl --tune` after API change | 2 | 1.0 | 5 | 1 | 10.0 | Qualified API calls added; plans not yet generated |
| Docs build job in CI + PR preview comment | 2 | 1.0 | 5 | 2 | 5.0 | Tests job already runs on 1.10 + latest |
| Widen JET coverage to saved plans in `example1` | 2 | 0.8 | 5 | 2 | 4.0 | Currently `@test_opt` covers the roundtrip plan |
| `emit_standalone` helper | 2 | 0.8 | 5 | 2 | 4.0 | Optional per guide |
| `Preferences.jl` compile-time baked plans | 2 | 0.5 | 5 | 3 | 1.7 | Optional; skip unless asked |

## DOING

- **Bake the self-tune winner into package internals.** `scripts/self_tune.jl` currently saves and validates a plan but the package still calls its original topo/DP/backtrack code. Exit: `scripts/self_tune.jl`'s winning plan is actually used by `tune!` (with a fallback), and all gates still pass.

## DONE

- **v0.1.0 — working prototype.** `Project.toml` with compat + test extras, `src` module, `ChoiceDAG`/`add_edge!`/`is_acyclic`, `tune!` with verification and structured `TuneResult`, `measure_edge` function barrier, DAG shortest-path DP, TOML persistence, `compile_plan`/`load_plan`, `JET.@test_opt` + Aqua + docstrings. `Pkg.test()` passes 32 tests.
- **example1 folder.** Deliberately slow beginner first iteration (untyped vectors, bubble sort, O(n²) scan), then a general DAG over `:lines → :pairs → :sorted → {part1, hist_dict/hist_rle} → {part1, part2}` with hand-written mergesort, quicksort, insertion sort, dict and run-length histograms, and three part-1 implementations. Reports the optimal paths and verified answers (11/13 on the fixture).
- **Regenerated random data.** `data/day00.txt` (200 lines, seed 42) and `example1/data.jl` generating deterministic real/test inputs with an overlapping test fixture.
- **Docs.** DocumenterVitepress site with a dedicated **Example** tab and a time-vs-memory section; builds to `docs/build/1`.
- **LLM-facing docs.** `llms.txt` and `DEPS_NOTES.md` (Chairmarks/Graphs/TOML contracts, performance rules, verification gates); `example1/README.jl` and `example1/AGENTS.jl`.
- **v0.2.0 — self-application.** `scripts/self_tune.jl` tunes AlgoDAG's own topo-sort / DP / backtrack alternatives and saves `plans/self_tune.toml`; winning path is e.g. `[:topo_idx, :dp_array, :backtrack]`. `Makefile` (`make check`) and `scripts/release.sh` re-run self-tuning on every release.
- **v0.3.0 — memory + Pareto.** Chairmarks `.allocs`/`.bytes` recorded per edge, Pareto frontier over `(time, bytes)` in `TuneResult` and plan TOML, `best_plan(; criterion=:time|:memory|:pareto)` with fastest as default, and Pareto reporting in `example1`.

## Acceptance checks

1. `make check` passes: `Pkg.test()` (including Aqua and JET), docs build, example1, self-tune.
2. `@b PLAN($real_lines)` matches the beginner solution with no extra allocations beyond the plan's measured bytes.
3. `mutates=true` edges are timed with fresh `deepcopy`; real execution does not corrupt the input.
4. Every release is tagged and published after all gates pass.
