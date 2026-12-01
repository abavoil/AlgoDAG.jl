# Use cases

These are the jobs the API is designed around. Each story ends with the API surface it asks for.

## 1. Advent of Code with an LLM (primary)

- *"I write five candidate implementations for a step. Prove they agree on the sample, then tell me which is fastest and why."* → `ChoiceDAG`, `add_edge!`, `tune!(...; test_input, expected_test)`, `TuneResult.path`, bottleneck table from `show`.
- *"When one disagrees, tell me the exact edge so I can fix it in one turn."* → errors that name the edge id, source/target nodes, both values and their types.
- *"I want to reuse the winner tomorrow without re-timing."* → `plan_path`, `load_plan`, a `const`-bound `CompiledPlan`.
- *"Show me the speed/memory trade-off, not just the winner."* → per-edge `.time`/`.allocs`/`.bytes`, `pareto`, `best_plan(; criterion=:memory)`.

## 2. Mixed-precision numerical pipeline

- *"Float32 and Float64 versions agree within rounding, not exactly; accept them as the same result."* → configurable `semantic_equal` with `rtol`/`atol`.
- *"Tell me when the values match but the types differ — that changes dispatch and allocations."* → `type_warning=:warn` naming the edge and both types.
- *"Compare tuples, arrays and dicts of results, not just scalars."* → recursive, structure-aware equivalence.
- *"Choose by memory as well as time."* → memory metrics and Pareto options (already present).

## 3. Library self-tuning at release

- *"Re-tune our own internals on every release and bake the winner."* → `scripts/self_tune.jl`, `Makefile`, `scripts/release.sh`.
- *"Validate before benchmarking and keep diagnostics out of the dependency list."* → verification gates, `JET.@test_opt` in tests, opt-in profiling scripts.

## What the API must provide

1. A small declarative graph API with unique edge ids and an acyclic invariant.
2. Verification on supplied inputs before any timing, with actionable errors.
3. A structured result plus a human-readable view of the same data.
4. A saved plan that can be reloaded and executed without dispatch or allocation overhead.
5. Time and memory metrics, with Pareto choices and fastest as the default.
6. A documented equivalence relation so "same value" is a guarantee, not an assumption.

Runnable examples: `examples/mixed_precision.jl` (Float32/Float64 kernels with tolerance and type-drift warnings) and `examples/self_tuning.jl` (an application tuning its own hot helper). See [Guarantees](guarantees.md) for the equality contract.
