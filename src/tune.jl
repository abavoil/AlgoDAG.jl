"""    ParetoOption

A non-dominated `(path, time, bytes, allocs)` plan discovered while tuning. Returned inside [`TuneResult`](@ref).
"""
struct ParetoOption
    path::Vector{EdgeId}
    time::Float64
    bytes::Int
    allocs::Int
end

"""    TuneResult

Structured result of [`tune_dag!`](@ref). Fields:

- `path::Vector{EdgeId}` — the winning edge path: fastest total, with near-ties resolved by `time_tol`.
- `estimated_time::Float64` — summed edge time, in seconds.
- `timings::Dict{EdgeId,Float64}` — measured time per edge, in seconds.
- `allocations::Dict{EdgeId,Int}` — allocation count per edge.
- `bytes::Dict{EdgeId,Int}` — bytes allocated per edge.
- `pareto::Vector{ParetoOption}` — non-dominated paths.
- `target::NodeId` — the node that was tuned to.
- `plan_path::Union{Nothing,String}` — the `plan_path` keyword passed to `tune_dag!`, or `nothing` when no plan was saved.

`show` prints a sorted bottleneck table; scripts can read the fields or the saved TOML.
"""
struct TuneResult
    path::Vector{EdgeId}
    estimated_time::Float64
    timings::Dict{EdgeId,Float64}
    allocations::Dict{EdgeId,Int}
    bytes::Dict{EdgeId,Int}
    pareto::Vector{ParetoOption}
    target::NodeId
    plan_path::Union{Nothing,String}
end

function Base.show(io::IO, ::MIME"text/plain", res::TuneResult)
    print(
        io,
        "TuneResult(target=",
        res.target,
        ", path=",
        res.path,
        ", estimated_time=",
        round(res.estimated_time; digits = 8),
        "s)",
    )
    isempty(res.path) && return
    total = max(sum(values(res.timings)), eps())
    println(io)
    println(io, "  * = edge in winning path; % is share of total benchmarked time")
    println(io, "    edge                 seconds      %   allocs     bytes")
    for id in sort(collect(keys(res.timings)); by = k -> -res.timings[k])
        t = res.timings[id]
        println(
            io,
            "  ",
            id in res.path ? "*" : " ",
            rpad(String(id), 20),
            lpad(round(t; digits = 9), 10),
            "  ",
            lpad(round(100 * t / total; digits = 1), 5),
            "%",
            lpad(res.allocations[id], 7),
            lpad(res.bytes[id], 9),
        )
    end
    if !isempty(res.pareto)
        println(
            io,
            "  Pareto frontier: ",
            length(res.pareto),
            " option(s); default = ",
            res.path,
        )
    end
    return nothing
end

"""    measure_edge(fn::F, x::X; mutates::Bool, seconds::Float64) where {F,X}

Benchmark one edge through a type-parameterized function barrier, returning `(time, allocs, bytes)`. `time` is seconds; mutating edges get a fresh `deepcopy` per evaluation.

```julia
m = measure_edge(identity, 1; mutates=false, seconds=0.01)
m.time
```
"""
function measure_edge(fn::F, x::X; mutates::Bool, seconds::Float64) where {F,X}
    s = if mutates
        # The copy is part of the edge: time it, and let Chairmarks pick evals so
        # a fast edge cannot quantise to a single zero-length sample.
        @b fn(deepcopy(x)) seconds=seconds
    else
        @b fn(x) seconds=seconds
    end
    return (
        time = max(s.time, 1e-9),
        allocs = round(Int, s.allocs),
        bytes = round(Int, s.bytes),
    )
end

function _apply(e::ChoiceEdge, x)
    return e.mutates ? e.fn(deepcopy(x)) : e.fn(x)
end

# Exact ties break by time, bytes, allocations, then path.
_pareto_key(p::ParetoOption) = (p.time, p.bytes, p.allocs, p.path)

# Near-ties resolve on reproducible metadata; `T` is the exact fastest total.
function _select_winner(options::Vector{ParetoOption}, T::Float64, time_tol::Float64)
    candidates = filter(p -> p.time <= T * (1 + time_tol), options)
    isempty(candidates) && return nothing
    return argmin(p -> (p.bytes, p.allocs, length(p.path), p.path), candidates)
end

# Tolerant dominance: b beats a only when its time is outside a's tolerance
# band and it is no worse on memory. The time relation is multiplicative and
# strictly transitive — b(1+t) < a and c(1+t) < b imply c(1+t)^2 < a, hence
# c(1+t) < a for t > 0 — and bytes/allocations are transitive as well, so this
# is a strict partial order and pruning does not depend on arrival order.
function _dominates(b::ParetoOption, a::ParetoOption, time_tol::Float64)
    (b.bytes <= a.bytes && b.allocs <= a.allocs) || return false
    if time_tol == 0
        b.time <= a.time || return false
        return b.time < a.time || b.bytes < a.bytes || b.allocs < a.allocs
    end
    return b.time * (1 + time_tol) < a.time
end

function _prune(labels::Vector{ParetoOption}, time_tol::Float64)
    kept = ParetoOption[]
    for a in sort(labels; by = _pareto_key)
        any(b -> b !== a && _dominates(b, a, time_tol), labels) || push!(kept, a)
    end
    return kept
end

# Reserve the min-byte, min-allocation and fastest options in that priority order
# (only the first two fit when n == 2), then fill spare slots from an even time
# spread. Reserved slots are never overwritten, so both selection criteria keep
# their extremes; the duplicate-free set also avoids shrinking the frontier.
function _cap_labels(labels::Vector{ParetoOption}, n::Int)
    length(labels) <= n && return labels
    sorted = sort(labels; by = _pareto_key)
    extremes = (
        argmin(i -> sorted[i].bytes, eachindex(sorted)),
        argmin(i -> sorted[i].allocs, eachindex(sorted)),
        1,
    )
    kept = Int[]
    for idx in extremes
        length(kept) >= n && break
        idx in kept || push!(kept, idx)
    end
    for idx in round.(Int, range(1, length(sorted); length = n))
        length(kept) >= n && break
        idx in kept && continue
        push!(kept, idx)
    end
    return sorted[sort(kept)]
end

function _save_plan(res::TuneResult, dag::ChoiceDAG, target::NodeId, path::String)
    mkpath(dirname(path))
    data = Dict{String,Any}(
        "start" => String(dag.start),
        "target" => String(target),
        "edges" => String.(res.path),
        "estimated_total_seconds" => res.estimated_time,
        "edge_timings" => Dict(String(k) => v for (k, v) in res.timings),
        "edge_allocations" => Dict(String(k) => v for (k, v) in res.allocations),
        "edge_bytes" => Dict(String(k) => v for (k, v) in res.bytes),
        "pareto" => [
            Dict{String,Any}(
                "edges" => String.(p.path),
                "time" => p.time,
                "bytes" => p.bytes,
                "allocs" => p.allocs,
            ) for p in res.pareto
        ],
    )
    open(path, "w") do io
        TOML.print(io, data)
    end
    return nothing
end

"""    tune_dag!(dag, target, real_input; plan_path=nothing, test_input=nothing, expected_test=nothing, seconds_per_edge=0.05, verify_all_edges=true, equivalent=semantic_equal, rtol=1e-8, atol=1e-10, type_warning=:warn, max_pareto=32, time_tol=0.01) -> TuneResult

Verify alternatives on `test_input`, benchmark every relevant edge, solve the fastest path, compute the time/bytes/allocations Pareto frontier, and optionally save a TOML plan.

Keywords:
- `test_input`: value fed to the alternatives for verification; defaults to `nothing`, which skips verification entirely — disagreeing alternatives then pass silently.
- `expected_test`: optional expected value checked at `target` during verification; requires `test_input`. This check runs only when verification runs — that is, when `verify_all_edges=true` (the default) and `test_input` is supplied. With `verify_all_edges=false`, `expected_test` is not checked even if `test_input` is provided.
- `plan_path`: TOML path to save the winning plan; `nothing` (default) saves nothing.
- `seconds_per_edge`: Chairmarks time budget per edge in seconds (default `0.05`).
- `verify_all_edges`: run the verification pass (default `true`); `false` compares no alternatives even when `test_input` is supplied.
- `equivalent`: two-argument relation replacing [`semantic_equal`](@ref); `rtol`/`atol` apply only to `semantic_equal`.
- `time_tol`: relative tolerance for near-ties (default `0.01`); totals within `T * (1 + time_tol)` of the fastest are resolved by bytes, allocations, step count, then edge ids.

`max_pareto` bounds the frontier kept at each node (default 32). When a node exceeds it, `tune_dag!` warns once and keeps a spread of up to `max_pareto` options — including the lowest-byte and lowest-allocation options — and evenly spaced options in between. An uncapped DAG with `n` independent trade-offs grows as 2^n; the cap keeps tuning bounded. Pass `typemax(Int)` to disable it.

Verification uses [`semantic_equal`](@ref) by default: equal values of different numeric types agree, floats use `rtol`/`atol`, and different concrete types for equivalent values emit a `type_warning` (`:warn`, `:error`, or `:none`). Pass a two-argument callable as `equivalent` to replace the relation entirely.

# Throws

`ArgumentError` if the DAG contains a cycle, if `target` is missing or unreachable from `start`, or if no timed path reaches it; if `type_warning` is not `:warn`, `:error` or `:none`, `max_pareto < 1`, or `time_tol < 0`; if `expected_test` is passed without `test_input`; or if verification fails — an alternative disagrees on `test_input`, the target differs from `expected_test`, or representation drift is configured as `type_warning = :error`. These verification checks, including the `expected_test` comparison, run only when `verify_all_edges=true` and `test_input` is supplied.

```julia
dag = ChoiceDAG(:lines)
add_edge!(dag, :parse, :lines, :vecs, identity)
res = tune_dag!(dag, :vecs, ["1 2"]; test_input=["1 2"], expected_test=["1 2"])
res.path  # [:parse]
```
"""
function tune_dag!(
    dag::ChoiceDAG,
    target::NodeId,
    real_input;
    plan_path::Union{Nothing,String} = nothing,
    test_input = nothing,
    expected_test = nothing,
    seconds_per_edge::Float64 = 0.05,
    verify_all_edges::Bool = true,
    equivalent = semantic_equal,
    rtol::Real = 1e-8,
    atol::Real = 1e-10,
    type_warning::Symbol = :warn,
    max_pareto::Int = 32,
    time_tol::Float64 = 0.01,
)
    time_tol >= 0 || throw(ArgumentError("time_tol must be >= 0, got $time_tol"))
    type_warning in (:warn, :error, :none) || throw(
        ArgumentError("type_warning must be :warn, :error or :none, got $type_warning"),
    )
    expected_test !== nothing &&
        test_input === nothing &&
        throw(ArgumentError("expected_test requires test_input to verify against"))
    max_pareto >= 1 || throw(ArgumentError("max_pareto must be >= 1, got $max_pareto"))
    compare(a, b) =
        equivalent === semantic_equal ? semantic_equal(a, b; rtol, atol) : equivalent(a, b)
    function check_type(e::ChoiceEdge, expected, got)
        typeof(expected) === typeof(got) && return
        msg =
            "edge :$(e.id) from :$(e.src) to :$(e.dst) produced $(typeof(got)) where " *
            "$(typeof(expected)) was established; values are equivalent but representation drift " *
            "can change dispatch and allocations"
        type_warning === :none && return
        type_warning === :error && throw(ArgumentError(msg))
        @warn msg
        return
    end
    g = _graph(dag)
    _is_acyclic(g) ||
        throw(ArgumentError("DAG contains a cycle; tune_dag! requires an acyclic graph"))
    haskey(dag.node_idx, target) ||
        throw(ArgumentError("target node $target is not in the DAG"))

    from_start = _reachable_from(g, dag, dag.start)
    to_target = _can_reach(g, dag, target)
    relevant = intersect(from_start, to_target)
    target in relevant ||
        throw(ArgumentError("target $target is unreachable from $(dag.start)"))
    topo = _topo_order(g, dag, relevant)

    # Verify every alternative agrees on the test input before spending time benchmarking.
    if verify_all_edges && test_input !== nothing
        test_values = Dict{NodeId,Any}(dag.start => test_input)
        for u in topo
            haskey(test_values, u) || continue
            for e in dag.adj[u]
                e.dst in relevant || continue
                out = _apply(e, test_values[u])
                if haskey(test_values, e.dst)
                    compare(test_values[e.dst], out) || throw(
                        ArgumentError(
                            "edge :$(e.id) from :$(e.src) to :$(e.dst) failed verification on test_input: " *
                            "expected $(test_values[e.dst]) (typeof $(typeof(test_values[e.dst]))), " *
                            "got $out (typeof $(typeof(out))); tolerance rtol=$rtol atol=$atol",
                        ),
                    )
                    check_type(e, test_values[e.dst], out)
                else
                    test_values[e.dst] = out
                end
            end
        end
        if expected_test !== nothing && haskey(test_values, target)
            compare(test_values[target], expected_test) || throw(
                ArgumentError(
                    "target $target produced $(test_values[target]) (typeof $(typeof(test_values[target]))) " *
                    "on test_input; expected $expected_test (typeof $(typeof(expected_test))); " *
                    "tolerance rtol=$rtol atol=$atol",
                ),
            )
        end
    end

    # Benchmark edges while propagating real values in topological order.
    edge_times = Dict{EdgeId,Float64}()
    edge_allocs = Dict{EdgeId,Int}()
    edge_bytes = Dict{EdgeId,Int}()
    real_values = Dict{NodeId,Any}(dag.start => real_input)
    for u in topo
        haskey(real_values, u) || continue
        x = real_values[u]
        for e in dag.adj[u]
            e.dst in relevant || continue
            m = measure_edge(e.fn, x; mutates = e.mutates, seconds = seconds_per_edge)
            edge_times[e.id] = m.time
            edge_allocs[e.id] = m.allocs
            edge_bytes[e.id] = m.bytes
            if !haskey(real_values, e.dst)
                real_values[e.dst] = _apply(e, x)
            end
        end
    end

    # Fastest path: shortest path in a DAG, O(V + E).
    # Exact time ties go to fewer bytes, then fewer allocations, then lower EdgeId.
    dist = Dict{NodeId,Float64}(n => Inf for n in relevant)
    dist_bytes = Dict{NodeId,Int}(n => 0 for n in relevant)
    dist_allocs = Dict{NodeId,Int}(n => 0 for n in relevant)
    dist[dag.start] = 0.0
    prev_edge = Dict{NodeId,EdgeId}(n => n for n in relevant)
    for u in topo
        for e in dag.adj[u]
            e.dst in relevant || continue
            cand = (
                dist[u] + edge_times[e.id],
                dist_bytes[u] + edge_bytes[e.id],
                dist_allocs[u] + edge_allocs[e.id],
                e.id,
            )
            current = (dist[e.dst], dist_bytes[e.dst], dist_allocs[e.dst], prev_edge[e.dst])
            if cand < current
                dist[e.dst], dist_bytes[e.dst], dist_allocs[e.dst], prev_edge[e.dst] = cand
            end
        end
    end
    isfinite(dist[target]) ||
        throw(ArgumentError("no timed path from $(dag.start) to $target"))
    path = EdgeId[]
    cur = target
    while cur != dag.start
        haskey(prev_edge, cur) ||
            throw(ArgumentError("path to $target broke at $cur; check edge connectivity"))
        eid = prev_edge[cur]
        pushfirst!(path, eid)
        cur = dag.edges[eid].src
    end

    # Pareto frontier over (time, bytes, allocs) across all reachable paths.
    labels = Dict{NodeId,Vector{ParetoOption}}(n => ParetoOption[] for n in relevant)
    push!(labels[dag.start], ParetoOption(EdgeId[], 0.0, 0, 0))
    warned = false
    for u in topo
        # Every predecessor of u is processed already, so its labels are complete:
        # prune/cap once here rather than re-pruning every node at every step.
        options = _prune(labels[u], time_tol)
        if length(options) > max_pareto
            dropped = length(options) - max_pareto
            options = _cap_labels(options, max_pareto)
            if !warned
                @warn "Pareto frontier capped at max_pareto=$max_pareto labels per node " *
                      "(node $u exceeded the cap by $dropped options); raise max_pareto " *
                      "to keep more time/memory trade-offs"
                warned = true
            end
        end
        labels[u] = options
        isempty(options) && continue
        for lab in options
            for e in dag.adj[u]
                e.dst in relevant || continue
                push!(
                    labels[e.dst],
                    ParetoOption(
                        [lab.path..., e.id],
                        lab.time + edge_times[e.id],
                        lab.bytes + edge_bytes[e.id],
                        lab.allocs + edge_allocs[e.id],
                    ),
                )
            end
        end
    end
    pareto = sort(labels[target]; by = _pareto_key)
    isempty(pareto) && push!(
        pareto,
        ParetoOption(
            path,
            dist[target],
            sum(edge_bytes[id] for id in path),
            sum(edge_allocs[id] for id in path),
        ),
    )

    # A near-tie is measurement noise, so let reproducible metadata decide.
    # time_tol = 0 keeps the exact DP path and time untouched.
    chosen_path, chosen_time = path, dist[target]
    if time_tol > 0
        winner = _select_winner(pareto, dist[target], time_tol)
        if winner !== nothing
            chosen_path, chosen_time = winner.path, winner.time
        end
    end

    res = TuneResult(
        chosen_path,
        chosen_time,
        edge_times,
        edge_allocs,
        edge_bytes,
        pareto,
        target,
        plan_path,
    )
    if plan_path !== nothing
        _save_plan(res, dag, target, plan_path)
    end
    return res
end

"""    best_plan(result::TuneResult; criterion=:time)

Select edges from a tuned result. `:time` (default) returns the fastest path, `:memory` the lowest-byte Pareto option, `:allocations` the lowest-allocation Pareto option, and `:pareto` all Pareto paths.

`:time`, `:memory` and `:allocations` return a `Vector{EdgeId}`; `:pareto` returns a `Vector{Vector{EdgeId}}`. The memory and allocation criteria fall back to `res.path` when no Pareto options were recorded. An unrecognised criterion throws `ArgumentError`.

```julia
res = tune_dag!(dag, :part1, lines)
best_plan(res)                  # fastest path
best_plan(res; criterion=:memory)
best_plan(res; criterion=:allocations)
```
"""
function best_plan(res::TuneResult; criterion::Symbol = :time)
    criterion === :time && return res.path
    if criterion === :memory
        isempty(res.pareto) && return res.path
        return argmin(p -> p.bytes, res.pareto).path
    end
    if criterion === :allocations
        isempty(res.pareto) && return res.path
        return argmin(p -> p.allocs, res.pareto).path
    end
    criterion === :pareto && return [p.path for p in res.pareto]
    throw(
        ArgumentError(
            "unknown criterion $criterion; use :time, :memory, :allocations, or :pareto",
        ),
    )
end

"""    tune!(args...; kwargs...)

Deprecated alias for [`tune_dag!`](@ref). Qualified `AlgoDAG.tune!` calls keep working; prefer `tune_dag!` in new code.

```julia
res = AlgoDAG.tune!(dag, :part1, lines)
```
"""
function tune!(args...; kwargs...)
    Base.depwarn("`AlgoDAG.tune!` is deprecated; use `tune_dag!` instead", :tune!)
    return tune_dag!(args...; kwargs...)
end
