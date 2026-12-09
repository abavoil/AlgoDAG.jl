# Opt-in diagnostics for one AlgoDAG edge. Not imported by the package, not in [deps].
#   julia --project=. scripts/diagnose.jl <edge-id>
# The CLI is standalone: nothing here runs during tune_dag! or plan execution.
using AlgoDAG
using InteractiveUtils
using Profile

include("digest.jl")

const _ROOT = normpath(joinpath(@__DIR__, ".."))

# JET is a test-only extra, so load it in a throwaway env instead of touching [deps].
# Julia's local registry is cached in the depot, so this needs no network.
function _ensure_jet()
    if Base.find_package("JET") === nothing
        Pkg = Base.require(Main, :Pkg)
        ENV["JULIA_PKG_OFFLINE"] = "true"
        Base.invokelatest(getfield(Pkg, :activate), mktempdir(); io = devnull)
        Base.invokelatest(getfield(Pkg, :add), "JET"; io = devnull)
        Base.invokelatest(getfield(Pkg, :develop); path = _ROOT, io = devnull)
    end
    return Base.require(Main, :JET)
end

# Type-stable barrier: sub-millisecond edges need many reps for the 1 ms CPU sampler.
@noinline function _profile_edge_loop(
    fn::F,
    x::X,
    reps::Int,
    sink::Ref{Any},
    mutates::Bool,
) where {F,X}
    for _ = 1:reps
        sink[] = mutates ? fn(deepcopy(x)) : fn(x)
    end
    return nothing
end

const _HARNESS = (
    "_profile_edge_loop",
    "_cpu_hotspots",
    "_alloc_hotspots",
    "_ensure_jet",
    "format_digest",
    "_demo_context",
    "diagnose",
    "main",
    "top-level scope",
    "_start",
    "exec_options",
    "include_string",
    "macro expansion",
)
_skip_frame(s::AbstractString) = any(occursin(h, s) for h in _HARNESS)

function _cpu_hotspots(fn, x; mutates::Bool, time::Float64)
    reps = _profile_reps(time)
    sink = Ref{Any}()
    Profile.clear()
    @profile _profile_edge_loop(fn, x, reps, sink, mutates)
    buf = IOBuffer()
    Profile.print(buf; format = :flat, sortedby = :overhead, mincount = 1, C = false)
    self = Dict{Tuple{String,Int},Float64}()
    funcs = Dict{Tuple{String,Int},String}()
    for line in split(String(take!(buf)), '\n')
        m = match(r"^\s*(\d+)\s+(\d+)\s+(\S+)\s+(\d+)\s+(.+)$", line)
        m === nothing && continue
        file, lno, fname = String(m[3]), parse(Int, m[4]), String(m[5])
        (_skip_frame(file) || _skip_frame(fname)) && continue
        key = (basename(file), lno)
        self[key] = get(self, key, 0.0) + parse(Float64, m[2])
        get!(funcs, key, first(split(fname, '(')))
    end
    total = max(sum(values(self)), 1.0)
    return Dict(k => (100 * v / total, funcs[k]) for (k, v) in self), reps
end

function _alloc_hotspots(fn, x; allocs::Integer, mutates::Bool)
    rate = allocs < 10_000 ? 1.0 : 0.01
    Profile.Allocs.clear()
    if mutates
        Profile.Allocs.@profile sample_rate = rate fn(deepcopy(x))
    else
        Profile.Allocs.@profile sample_rate = rate fn(x)
    end
    res = Profile.Allocs.fetch()
    bytes = Dict{Tuple{String,Int},Float64}()
    types = Dict{Tuple{String,Int},String}()
    funcs = Dict{Tuple{String,Int},String}()
    for s in res.allocs
        # The profiler's own sample buffer is not an allocation made by the edge.
        _is_profiler_alloc(s) && continue
        frs = filter(
            fr ->
                occursin(".jl", String(fr.file)) && !occursin("@Base/", String(fr.file)),
            s.stacktrace,
        )
        isempty(frs) && continue
        fr = frs[1]
        key = (basename(String(fr.file)), fr.line)
        bytes[key] = get(bytes, key, 0.0) + s.size
        get!(types, key, sprint(show, s.type))
        get!(funcs, key, first(split(String(fr.func), '(')))
    end
    total = max(sum(values(bytes)), 1.0)
    return Dict(k => (100 * v / total, types[k], funcs[k]) for (k, v) in bytes), rate
end

function diagnose(edge::AlgoDAG.ChoiceEdge, x, res::AlgoDAG.TuneResult, id::Symbol)
    t = get(res.timings, id, NaN)
    allocs = get(res.allocations, id, 0)
    nb = get(res.bytes, id, 0)
    path_total = sum(res.timings[i] for i in res.path; init = 0.0)
    share = 100 * t / max(id in res.path ? path_total : sum(values(res.timings)), eps())

    println("=== @code_warntype :", id, " ===")
    InteractiveUtils.code_warntype(stdout, edge.fn, (typeof(x),))

    jet = _ensure_jet()
    println("\n=== JET report :", id, " ===")
    report = Base.invokelatest(getfield(jet, :report_opt), edge.fn, (typeof(x),))
    Base.invokelatest(show, stdout, MIME"text/plain"(), report)
    println()

    cwt = IOBuffer()
    InteractiveUtils.code_warntype(cwt, edge.fn, (typeof(x),))
    cwts = String(take!(cwt))
    cpu, reps = _cpu_hotspots(edge.fn, x; mutates = edge.mutates, time = t)
    mem, rate = _alloc_hotspots(edge.fn, x; allocs, mutates = edge.mutates)
    site_keys = sort(
        collect(union(keys(cpu), keys(mem)));
        by = k -> -max(get(cpu, k, (0.0, ""))[1], get(mem, k, (0.0, "", ""))[1]),
    )
    tail = (0.0, 0.0)
    if length(site_keys) > 6
        rest = site_keys[7:end]
        tail = (
            sum(get(cpu, k, (0.0, ""))[1] for k in rest),
            sum(get(mem, k, (0.0, "", ""))[1] for k in rest),
        )
        site_keys = site_keys[1:6]
    end
    files = unique(k[1] for k in site_keys)
    alias = Dict(f => "@$i" for (i, f) in enumerate(files))
    hotspots = Hotspot[]
    for k in site_keys
        tp, fn = get(cpu, k, (0.0, get(mem, k, (0.0, "", ""))[3]))
        bp, typ, mfn = get(mem, k, (0.0, "-", fn))
        push!(
            hotspots,
            Hotspot(
                tp,
                bp,
                typ,
                alias[k[1]] * ":" * string(k[2]),
                isempty(fn) ? mfn : fn,
                "-",
                _tags(cwts, typ, fn * " " * mfn, x),
            ),
        )
    end
    println("\n=== compact digest :", id, " ===")
    print(
        format_digest(
            id,
            edge.src,
            edge.dst,
            t,
            allocs,
            nb,
            share,
            reps,
            rate,
            files,
            hotspots;
            tail,
        ),
    )
    return nothing
end

# Demo edges live at top level so @code_warntype shows concrete signatures, not closure ::Any.
function _parse_split(ls)
    n = length(ls)
    a = Vector{Int}(undef, n)
    b = Vector{Int}(undef, n)
    @inbounds for (i, line) in enumerate(ls)
        p = split(line)
        a[i] = parse(Int, p[1])
        b[i] = parse(Int, p[2])
    end
    (a, b)
end
_parse_manual(ls) = ((a, b) = _parse_split(ls); (Float64.(a), Float64.(b)))
function _part1_loop((a, b))
    s = 0
    @inbounds for i in eachindex(a, b)
        s += abs(a[i] - b[i])
    end
    s
end
_part1_broadcast((a, b)) = sum(abs.(a .- b))

# A small, self-contained context so the CLI works out of the box with real example data.
function _demo_context()
    lines = readlines(joinpath(_ROOT, "examples", "example_aoc", "data", "data.txt"))
    dag = ChoiceDAG(:lines)
    AlgoDAG.add_edge!(dag, :parse_split, :lines, :pairs, _parse_split)
    AlgoDAG.add_edge!(dag, :parse_manual, :lines, :pairs, _parse_manual)
    AlgoDAG.add_edge!(dag, :p1_loop, :pairs, :part1, _part1_loop)
    AlgoDAG.add_edge!(dag, :p1_broadcast, :pairs, :part1, _part1_broadcast)
    res = AlgoDAG.tune_dag!(
        dag,
        :part1,
        lines;
        test_input = lines[1:min(5, end)],
        type_warning = :none,
        seconds_per_edge = 0.01,
    )
    inputs = Dict{Symbol,Any}(
        :parse_split => lines,
        :parse_manual => lines,
        :p1_loop => _parse_split(lines),
        :p1_broadcast => _parse_split(lines),
    )
    return dag, inputs, res
end

function main(args::Vector{String})
    isempty(args) &&
        throw(ArgumentError("usage: julia --project=. scripts/diagnose.jl <edge-id>"))
    raw = first(args)
    id = Symbol(startswith(raw, ":") ? raw[2:end] : raw)
    dag, inputs, res = _demo_context()
    haskey(dag.edges, id) || throw(
        ArgumentError("unknown edge id :$id; known: $(sort(collect(keys(dag.edges))))"),
    )
    diagnose(dag.edges[id], inputs[id], res, id)
    return 0
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
