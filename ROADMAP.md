# Roadmap — AlgoDAG.jl

Prioritization uses **AI-RICE** (see scoring below). `TODO → DOING → DONE` board; DOING is capped at 1–2 items and each must have a clear exit check.

**Score = (Impact × Confidence × Data Readiness) / Effort**
- Impact 1–5, Data Readiness 1–5 (5 = data in hand; 1 = must acquire first), Effort 1–5 (higher = costlier), Confidence 0.2–1.0.
- **Gates** before moving to DOING: **E**val exists · **B**aseline built first · **R**isk (no hallucination/privacy concerns here; keep `mutates` input-safety). All three must be yes, or pair with a prerequisite task.

## TODO

| Task | I | C | DR | E | Score | Gates | Notes |
|---|---|---|---|---|---|---|---|
| Add `data/day00.txt` + `data/day00_test.txt` | 5 | 1.0 | 1 | 2 | 2.5 | B | Blocks tuning; data prep must happen first |
| `emit_standalone` helper (copy-paste no-dep solution) | 2 | 0.8 | 5 | 2 | 4.0 | — | Optional per guide; do after core passes |
| `Preferences.jl` compile-time baked plans | 2 | 0.5 | 5 | 3 | 1.7 | — | Optional; skip unless asked |

## DOING

- **Core package — baseline first.** `graph.jl` types + `ChoiceDAG`/`add_edge!` (unique ids, acyclic check), baseline candidate functions, `tune!` (topo verify → barrier-timed edges → DAG shortest-path DP → TOML save), `compile.jl` (`CompiledPlan` + `load_plan`). Exit: `Pkg.test()` green on the core tests and `examples/day00.jl --tune` writes both plan files.

## DONE

- Empty — track completed items here with the date they landed.

## Acceptance checks (define DONE for the core)

1. `Pkg.test()` passes: cycle rejection, mismatching-alternative detection (error names edge id), DP picks synthetic fastest path, `CompiledPlan` matches manual composition.
2. `@b SOLVE_P1($real_lines)` matches `p1_best(sort_best(parse_best(real_lines)))` with 0 extra allocations.
3. `mutates=true` edge is timed accurately (fresh `deepcopy` per eval); real execution doesn't corrupt `real_lines`.
