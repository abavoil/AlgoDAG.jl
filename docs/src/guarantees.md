# Guarantees and equivalence

## What verification promises

Before any edge is benchmarked, `tune_dag!` checks every alternative that reaches the same node — but only when you pass `test_input`; the default `nothing` skips verification entirely, so disagreeing alternatives pass silently. The default relation is **semantic equality, not identity**: different numeric types with equal values are accepted, and floating-point results use a tolerance.

- `1`, `1.0` and `1//1` are equal. `[1, 2]` and `[1.0, 2.0]` are equal. `(1, 2)` and `(1.0, 2.0)` are equal.
- Two floats within `rtol`/`atol` (defaults `1e-8` / `1e-10`) are equal; two NaNs are equal to each other.
- `Bool` and a plain number are **not** equal (`true` and `1` are different kinds of result).
- A scalar and a one-element container, or a vector and a tuple, are **not** equal — those are different representations and belong at different nodes.

## Representation drift

When two alternatives are semantically equal but have different concrete types, that is a warning, not an error: the value is correct, but downstream dispatch and allocations may change. `type_warning = :warn` (default) names the edge and both types; `:error` makes it fatal; `:none` silences it. This keeps the zero-overhead goal visible without blocking legitimate mixed-precision work.

A stricter mode is deferred and not yet implemented: nodes will be able to declare an expected representation type, and edges will have to produce that type (or convert explicitly).

## Other guarantees

1. `expected_test` is checked at the target node.
2. Saved plans reference known edge ids and chain from `start` to the declared target; `load_plan` rejects broken chains.
3. Loaded plans are type-stable — enforced with `JET.@test_opt` in the test suite.
4. `mutates=true` edges are verified and benchmarked on fresh copies, and compiled plans deepcopy the input before each mutating edge, so execution matches tuning and input data is not corrupted. Execution has zero dispatch; mutating edges pay one deepcopy.
5. Input determinism is the caller's responsibility: `tune_dag!` never seeds or advances the global RNG.
6. Diagnostics are strictly opt-in. `scripts/diagnose.jl` is a standalone CLI that loads JET in a throwaway environment; it adds no runtime dependency and never changes `tune_dag!` or compiled-plan behaviour.
7. Exactly tied measured times are resolved by bytes, then allocations, then edge id (or path, in the Pareto list), in the shortest-path DP and in Pareto ordering. That ordering key only sorts options; it never discards one. When two options tie on all three metrics, both survive as distinct choices. Only exact equality is a tie: near-equal times still favour the faster edge, and a saved plan is the way to pin that choice.

## What is not guaranteed

Verification is on the inputs you supply, not a proof of equivalence for all inputs. Custom structs fall back to `==`; define `==` on your own types or pass a custom `equivalent` callable. Dict keys are matched with `isequal`, so float keys that differ only by tolerance are not matched.
