# Mathematics and references

This page records the model and selection rules the code implements, then points to related work. It is a reference, not a tutorial: for usage see [Examples](example.md), and for the equality contract see [Guarantees and equivalence](guarantees.md).

## The model

A **node** is a `(value, representation)` pair. An **edge** is one alternative implementation of a transition from a source node to a destination node; edge ids are unique because saved plans refer to them by name. A **plan** is a path from `start` to `target`, and `tune_dag!` requires the graph to be acyclic.

Representation is part of the state, not a detail of the value. `:pairs` (unsorted) and `:sorted` must stay separate nodes: the cheapest way to reach `:sorted` need not pass through the cheapest way to reach `:pairs`, so collapsing them into one node would remove the best prefix from consideration and break the dynamic program's optimal substructure. The same reasoning applies to any two nodes holding equal values in different representations.

A chosen plan is persisted as edge ids and reloaded as a concrete `Tuple` of functions. `CompiledPlan` unrolls it with `@inline _run_plan(Base.tail(funcs), first(funcs)(x))`, so a `const`-bound plan executes with zero dispatch; edges marked `mutates=true` pay one `deepcopy` per call.

## Choosing a plan

`src/tune.jl` solves two related problems.

**Fastest path.** In topological order it keeps, per node, a tuple `(time, bytes, allocs, edge_id)` and relaxes every outgoing edge by adding the measured edge metrics. Time is the sum of edge times; the shortest path in a DAG costs `O(V + E)`. Exact ties are ordered by bytes, then allocations, then the lower `EdgeId`. Only nodes reachable from `start` that can also reach `target` take part.

**Pareto frontier.** Each node carries a list of `ParetoOption(path, time, bytes, allocs)` labels, extended along edges in the same topological order. A label `b` dominates `a` when `b` is no worse on bytes and allocations and strictly better on time outside `a`'s tolerance band: `_dominates` uses `b.time * (1 + time_tol) < a.time` when `time_tol > 0`, and an exact, strict-improvement comparison when it is zero. `_prune` keeps the non-dominated labels; the relation is a strict partial order, so pruning does not depend on arrival order. `max_pareto` (default 32) caps the labels kept per node: `_cap_labels` reserves the lowest-byte, lowest-allocation and fastest options first, then fills spare slots from an even time spread, and warns once when the cap bites. An uncapped DAG with `n` independent trade-offs grows like `2^n`; the cap bounds that growth, and `typemax(Int)` disables it.

**Near-ties.** `time_tol` (default `0.01`) converts a near-tie into a tie: `_select_winner` collects options with `time <= T * (1 + time_tol)`, where `T` is the exact fastest total, then picks the minimum of `(bytes, allocations, step count, edge ids)`. A path exactly at the boundary is included, so noise that moves it across that line can still flip the winner. `res.pareto` is separate: it stays sorted by the exact-time key `_pareto_key(p::ParetoOption) = (p.time, p.bytes, p.allocs, p.path)` and reports the real trade-offs, not the tie set.

## Verification

Verification is **opt-in**: pass `test_input`; the default `nothing` skips it entirely, so disagreeing alternatives pass silently (`verify_all_edges=false` also skips it). The default relation is `semantic_equal`, applied recursively to containers: `1`, `1.0` and `1//1` agree; floats use `rtol=1e-8` and `atol=1e-10`, and two NaNs agree; `Bool` is never equal to a number; a scalar is not a one-element container, and a vector is not a tuple. `missing`, `Dict` keys (`isequal`) and custom structs (fallback `==`, or a caller's `equivalent` callable) follow the contract on [Guarantees and equivalence](guarantees.md). A failure names the edge, both values and both types; `expected_test`, when supplied, is checked at the target — but only when verification runs (`verify_all_edges=true` and `test_input` supplied). With `verify_all_edges=false`, the `expected_test` check is skipped even when both `test_input` and `expected_test` are provided.

Values that are semantically equal but have different concrete types are representation drift: `type_warning` names the edge and both types (`:warn` by default, `:error` fatal, `:none` silent) because downstream dispatch and allocations can change. Strict node-declared representation is deferred and not implemented.

## Measurement and noise

Chairmarks reports the **minimum** of its samples (`.time` in seconds, plus `.allocs` and `.bytes`), not a mean. `measure_edge` calls it through a type-parameterized function barrier so `F` and `X` are concrete at the call site. The error of a minimum of `n` samples falls like `σ / sqrt(2 ln n)` rather than `σ / sqrt(n)`: extra samples have log-diminishing returns — going from 100 to 1000 samples buys about 1.22× — and halving the error requires quadrupling `ln n`. The bottleneck is the spread `σ`, not the sample count.

That is why the package documents a noise floor instead of promising reproducibility: every `tune_dag!` run re-measures every edge. It is also why `time_tol` exists — differences below the noise floor are treated as ties and settled on reproducible metadata instead of jitter. `time_tol` must exceed the measured noise floor of the edges it covers; on a machine where that floor is above the default, raise it or commit the plan.

## Budget allocation (parked)

`tune_dag!` gives each relevant edge the same per-edge budget (`seconds_per_edge`, default `0.05` s), so tuning costs roughly `edges × seconds_per_edge` and spends as much on an edge that decides the plan as on one that cannot. A total-budget view would instead split a fixed sum across edges, weighting those that matter to the decision.

Neyman's allocation for stratified sampling is `n_h ∝ N_h S_h / sqrt(c_h)`: the sample count grows with stratum size and spread, and falls with the square root of per-sample cost. For this cost model — one edge sample costs its execution time `t_i`, and each edge is a stratum — it reduces to `n_i ∝ sqrt(t_i)`: spend more wall-clock on slower edges when the aim is to minimise the variance of a summed path time.

OCBA starts from a different question: a tuner does not estimate a mean, it selects the best alternative, so the budget should go to the designs that could still win. Successive halving over the Pareto labels — dropping dominated paths and refining only the top few — would cut tuning wall-clock far more than re-weighting samples. **None of this is implemented**: it must not be implemented without an explicit request. Issue [#87](https://github.com/abavoil/AlgoDAG.jl/issues/87) records the idea as parked and states the rule: "It must **not** be picked up by an agent, scored into `Todo`, or implemented opportunistically. Work on it only if a human explicitly asks for it by name and states why." The shipped alternative is `time_tol`, which handles decision instability at zero measurement cost.

## References

**Plan selection and autotuning with measurement**

1. Frigo & Johnson (2005), [The Design and Implementation of FFTW3](https://doi.org/10.1109/JPROC.2004.840301). FFTW benchmarks alternative algorithms and stores the fastest plan; AlgoDAG takes the same benchmark-alternatives-then-persist-a-winner shape, with no FFT-specific algorithm.
2. Whaley & Petitet (2005), [Minimizing development and maintenance costs in supporting persistently optimized BLAS](https://doi.org/10.1002/spe.626) (ATLAS). Empirical autotuning over implementations; AlgoDAG takes the idea that the machine, not the author, picks the implementation.
3. Chen et al. (2018), [TVM: An Automated End-to-End Optimizing Compiler for Deep Learning](https://www.usenix.org/conference/osdi18/presentation/chen). TVM/Ansor search over operator implementations; not used here, listed for context — AlgoDAG inherits a fixed DAG of alternatives rather than searching a code space.
4. Panchekha et al. (2015), [Automatically Improving Accuracy for Floating Point Expressions](https://doi.org/10.1145/2737924.2737959) (Herbie). Rewrite search for numerical accuracy; not used here, listed for context — AlgoDAG accepts near-equal floats through `rtol`/`atol` instead of rewriting them.
5. Rocklin (2015), [Dask: Parallel Computation with Blocked algorithms and Task Scheduling](https://doi.org/10.25080/Majora-7b98e3ed-013). Task-graph scheduling; not used here, listed for context — AlgoDAG schedules nothing and runs one chosen path.

**Julia ecosystem**

6. SciML (checked 2026), [LinearSolveAutotune.jl](https://github.com/SciML/LinearSolve.jl/tree/main/lib/LinearSolveAutotune). The closest prior art (see `DEPS_NOTES.md`): benchmarks solvers, selects winners and stores them in `Preferences`; not used here, listed for context — AlgoDAG adds no dependency and keeps its winner in a TOML plan.
7. JuliaCI contributors, [BenchmarkTools.jl](https://github.com/JuliaCI/BenchmarkTools.jl). Not used here, listed for context — `DEPS_NOTES.md` rules out its `@benchmark`/`setup`/`samples` patterns.
8. Lilith Hafner (2023), [Chairmarks.jl](https://github.com/LilithHafner/Chairmarks.jl). Used directly: `measure_edge` reads `.time`, `.allocs` and `.bytes` from `@b` behind a function barrier.

**Statistics and budget allocation**

9. Neyman (1934), [On the Two Different Aspects of the Representative Method: The Method of Stratified Sampling and the Method of Purposive Selection](https://doi.org/10.2307/2342192). Source of the allocation formula in the parked section; not used here, listed for context.
10. Chen, Chen, Lin & Yücesan (1999), [An asymptotic allocation for simultaneous simulation experiments](https://doi.org/10.1145/324138.324242) (WSC 1999); Chen & Lee (2010), [Stochastic Simulation Optimization: An Optimal Computing Budget Allocation](https://doi.org/10.1142/7437) (World Scientific). OCBA allocates budget to select the best alternative, not to estimate a mean; not used here, listed for context.
11. Jamieson & Talwalkar (2016), [Non-stochastic Best Arm Identification and Hyperparameter Optimization](https://proceedings.mlr.press/v51/jamieson16.html). Successive halving; not used here, listed for context in the parked section.
12. Chen & Revels (2016), [Robust benchmarking in noisy environments](https://arxiv.org/abs/1608.04295). The minimum-based estimator and its noise floor; not used here, listed for context — the same estimator underlies Chairmarks.
13. Georges, Buytaert & Eeckhout (2007), [Statistically Rigorous Java Performance Evaluation](https://doi.org/10.1145/1297027.1297033). Confidence intervals and rank uncertainty when comparing performance; not used here, listed for context.
