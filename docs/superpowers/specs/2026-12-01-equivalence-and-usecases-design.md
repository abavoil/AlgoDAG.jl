# Design: use cases and node-equivalence guarantee

Date: 2026-12-01. Status: approach approved by the user. This is a documentation/design change only — no product code was modified.

## Intent and why

`AlgoDAG.jl` currently verifies alternatives at a node with Julia's `==`. That already treats `1`, `1.0` and `1//1` as equal and compares containers elementwise, but two gaps remain: floating-point results from different summation orders fail exact equality, and equal-valued values of different types can silently change downstream dispatch, undermining the zero-overhead goal. The user wants explicit guarantees and a design driven by real use cases.

## Goals

- Write user stories for the primary use case and two others; derive API requirements from them.
- Define a default equivalence relation that is semantic (value-based), float-tolerant, and detects representation drift.
- Record a stricter node-declared-representation mode as future work, not current scope.

## Non-goals / anti-goals

- Not proving general program equivalence — verification is on supplied inputs only.
- Not normalizing representations automatically; that would hide real dispatch/allocation costs.
- Not adding runtime dependencies for diagnostics; those stay opt-in scripts.
- Not changing `tune!`, `==` behavior, or any package code in this change.

## Approaches considered

1. **Strict type identity** (`typeof(a) === typeof(b)`): simplest and best for dispatch, but rejects numerically identical values of different numeric types, which conflicts with the mixed-precision use case. Rejected as default.
2. **Node-declared representation**: each node declares an expected type and edges must produce or convert to it. Strongest guarantee and best for performance, but adds API surface and user work. Deferred to the roadmap as a strict mode, per the user.
3. **Semantic equality + tolerance + type warning** (chosen): compare values recursively with `isapprox` for floats and `==` for integers, accept different numeric types as equal, but warn when the concrete types differ. Keeps AoC exact, supports mixed precision, and makes representation drift visible without blocking the user.

## Design (decisions and my calls)

### Default equivalence: `semantic_equal(a, b; rtol=1e-8, atol=1e-10)`

- `AbstractFloat` (including mixed integer/float): `isapprox`; two NaNs are equivalent via `isequal` semantics; `missing` handled by `isequal`.
- Integers/rationals: `==`.
- `Bool` vs a non-Bool number: **not** equivalent (my call) — `true == 1` in Julia would mask bugs.
- Arrays: same axes, elementwise `semantic_equal`. Tuples/NamedTuples: same length/keys, elementwise. `Dict`: same keys under `isequal`, values compared recursively. `Set`: `isequal` membership.
- Other structs: fall back to `==`; custom structs should define `==` or the caller supplies a custom `equiv`.
- A container and a scalar of the same values are not equivalent; representation is modeled as separate nodes.

### API shape (future implementation)

`tune!(...; equivalent=semantic_equal, rtol=1e-8, atol=1e-10, type_warning=:warn, verify_on=:test)`; `equivalent` may be any callable `(a, b) -> Bool`. `type_warning` ∈ `:warn` (default), `:error`, `:none`; when equivalent values have different `typeof`, report the edge id and both types. A verification failure reports edge id, node, both values, both types and the tolerance used.

Canonical value at a node remains the first edge's output in topological order; designating a canonical edge explicitly is deferred with the strict mode.

### Guarantees

1. All values arriving at a node are equivalent under the chosen relation, checked before any benchmarking.
2. `expected_test` is checked at the target node.
3. Saved plans reference known edge ids and chain from `start` to the declared target.
4. Loaded plans are type-stable (`JET.@test_opt` gate in tests).
5. `mutates=true` edges get fresh copies during verification and benchmarking.
6. Determinism of inputs is the caller's responsibility; `tune!` never seeds RNG.

### Strict mode (deferred to roadmap)

Node-level representation declaration (e.g. `set_repr!(dag, node; type=...)`) plus `equivalence=:strict` requiring identical `typeof`, with explicit conversion or rejection at the boundary.

## What is left to the builder

Implement `semantic_equal` and the new `tune!` keywords with tests for Int-vs-Float, float tolerance, Bool-vs-Int, NaN/missing, containers, and type-warning modes; then add the strict node-representation mode from the roadmap.
