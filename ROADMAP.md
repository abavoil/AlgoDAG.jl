# Roadmap — AlgoDAG.jl

Prioritization uses **AI-RICE** (see scoring below). `TODO → DOING → DONE` board; DOING is capped at 1–2 items and each must have a clear exit check.

**Score = (Impact × Confidence × Data Readiness) / Effort**
- Impact 1–5, Data Readiness 1–5 (5 = data in hand; 1 = must acquire first), Effort 1–5 (higher = costlier), Confidence 0.2–1.0.
- **Gates** before moving to DOING: **E**val exists · **B**aseline built first · **R**isk (keep `mutates` input-safety). All three must be yes, or pair with a prerequisite task.

## TODO

Everything below is needed for a working prototype. Highest score goes first, unless blocked by a dependency listed in Notes.

| Task | I | C | DR | E | Score | Gates | Notes |
|---|---|---|---|---|---|---|---|
| Reachability-restricted topo order + cycle rejection in `tune!` | 4 | 1.0 | 5 | 2 | 10.0 | E✓ B✓ R✓ | Prerequisite for DP; use `Graphs.topological_sort_by_dfs` on the start→target subgraph |
| Implement `tune!` correctness verification on `test_input` | 5 | 1.0 | 5 | 2 | 12.5 | E✓ B✓ R✓ | Error must name the disagreeing `EdgeId`; compare all alternatives at each node |
| Implement DAG shortest-path DP + `prev_edge` backtrack | 5 | 1.0 | 5 | 2 | 12.5 | E✓ B✓ R✓ | Depends on topo order; return best edge ids forward |
| Implement `measure_edge` function barrier with Chairmarks | 5 | 0.5 | 5 | 3 | 4.2 | E✓ B✓ R✓ | `where {F,X}` barrier; `mutates` → `deepcopy` + `evals=1`; timings in seconds |
| TOML plan save + `load_plan` with connectivity validation | 4 | 1.0 | 5 | 2 | 10.0 | E✓ B✓ R✓ | Depends on DP; validate `src`/`dst` chain in `dag` on load |
| Unit tests for every acceptance check below | 4 | 1.0 | 5 | 3 | 6.7 | E✓ B✓ R✓ | Add as each feature lands; do not batch at the end |
| End-to-end zero-allocation benchmark check | 5 | 0.5 | 5 | 3 | 4.2 | E✓ B✓ R✓ | `@b SOLVE_P1($real_lines)` vs manual composition, 0 extra allocations |
| Docs build job in CI + PR preview comment | 2 | 1.0 | 5 | 2 | 5.0 | E✓ B✓ R✓ | `docs/make.jl` already builds locally; wire it into Actions |
| README quickstart | 2 | 1.0 | 5 | 1 | 10.0 | E✓ B✓ R✓ | Setup, tune, run, docs commands |
| `emit_standalone` helper (copy-paste no-dep solution) | 2 | 0.8 | 5 | 2 | 4.0 | E✓ B✓ R✓ | Optional per guide; after prototype passes |
| `Preferences.jl` compile-time baked plans | 2 | 0.5 | 5 | 3 | 1.7 | E✓ B✓ R✓ | Optional; skip unless asked |

## DOING

- **Core package — `tune!` pipeline.** Implement topo order + verification + `measure_edge` + DP + TOML save/load together in `tune.jl`, then wire `examples/day00.jl --tune` to produce both plan files. Exit: all acceptance checks below pass and `julia --project examples/day00.jl` runs the saved plans.

## DONE

- Package skeleton + health tooling — `Project.toml` (compat + test extras), `src` module, `graph.jl` core (`ChoiceDAG`, `add_edge!`, `is_acyclic`), `compile.jl` (`CompiledPlan`, `compile_plan`), Aqua + JET + JuliaFormatter, CI workflow. `Pkg.test()` passes 18 tests.
- `examples/day00.jl` — full Day 1 candidate implementations and DAG assembly from the implementation guide.
- `data/day00_test.txt` (AoC sample, answers 11/31) and `data/day00.txt` (deterministic 200-line stand-in — replace with your real AoC input before tuning).
- DocumenterVitepress docs with a dedicated **Example** page/tab.

## Acceptance checks (define DONE for the prototype)

1. `Pkg.test()` passes: cycle rejection, mismatching-alternative detection (error names edge id), DP picks synthetic fastest path, `CompiledPlan` matches manual composition.
2. `@b SOLVE_P1($real_lines)` matches `p1_best(sort_best(parse_best(real_lines)))` with 0 extra allocations.
3. `mutates=true` edge is timed accurately (fresh `deepcopy` per eval); real execution doesn't corrupt `real_lines`.
4. `julia --project examples/day00.jl --tune` writes both plan files, and a plain run prints 11/31 on the test input.
