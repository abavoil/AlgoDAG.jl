# Self tuning of AlgoDAG.jl

> **User story:** As a library maintainer, I want to re-tune my own hot helper on every release and bake the winner into the shipped code, so that I always run the fastest verified alternative. (See [Use cases on Home](index.md#use-cases).)

The [`examples/self_tuning/self_tuning.jl`](https://github.com/abavoil/AlgoDAG.jl/blob/main/examples/self_tuning/self_tuning.jl) example is an application that tunes one of its own helpers: frequency counting of integer IDs in `1:K` (`K = 64`), with a downstream `score` consumer.

## What it demonstrates

- Three interchangeable implementations produce the *same* representation — a `Vector{Int}` of counts — so they are alternatives into one `:counts` node: `counts_dict` (Dict accumulation), `counts_vec` (one allocation, direct indexing), and `counts_rle` (which consumes a separate `:sorted` node).
- Nodes are named by (value, representation): `:ids`, `:sorted`, `:counts`, `:score`. Keeping `:sorted` separate is what lets the RLE path exist.
- Verification uses an independent reference implementation plus `rtol = 1e-8`, `atol = 1e-10` and `type_warning = :warn`. The tuner prints the bottleneck table, the winning path, the lowest-memory option and the Pareto frontier.
- The winning plan is saved to `examples/self_tuning/plans/self_tuning_demo.toml`, loaded into a `const` plan and cross-checked against the reference.

## The "verified losers stay" policy

Keep all verified alternatives in **one source file** — they are the search space for future re-tuning, because hardware, data distributions and Julia versions change, so today's loser can be tomorrow's winner. Do not create a "loser code" folder: it duplicates code and lets copies drift out of sync with the winner.

The plan TOML is the *data* record: it holds the winner and every edge's time, allocations and bytes. Only the winning path is baked into a `const CompiledPlan` (zero overhead). Code that *fails* verification is a separate matter and may be archived; verified alternatives stay where the tuner can find them.

## Run it from the repository root

```bash
julia --project=. examples/self_tuning/self_tuning.jl
make self-tuning-example
```

The plan lives in `examples/self_tuning/plans/`; the script resolves it from `@__DIR__`. AlgoDAG's own self-application is separate: `scripts/self_tune.jl` writes `scripts/plans/self_tune.toml` via `make self-tune`.
