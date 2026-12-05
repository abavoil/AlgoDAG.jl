# Pure, dependency-free formatting for the compact Candidate A edge digest.
# Included by scripts/diagnose.jl and by test/runtests.jl (no stdlib imports here).
struct Hotspot
    tpercent::Float64
    bpercent::Float64
    typ::String
    loc::String
    func::String
    origin::String
    tags::String
end

_fmt_time(t::Float64) =
    t < 1e-3 ? string(round(t * 1e6; digits = 1), "μs") :
    t < 1 ? string(round(t * 1e3; digits = 1), "ms") : string(round(t; digits = 2), "s")
_fmt_bytes(n::Integer) =
    n ≥ 1 << 20 ? string(round(n / (1 << 20); digits = 1), "MiB") :
    n ≥ 1024 ? string(round(n / 1024; digits = 1), "KiB") : string(n, "B")
_fmt_count(n::Integer) = n ≥ 1000 ? string(round(n / 1000; digits = 1), "k") : string(n)

# Batch sub-millisecond edges so the 1 ms CPU sampler sees enough samples.
_profile_reps(t::Float64) = clamp(round(Int, 0.15 / max(t, 1e-9)), 1, 100_000)

_is_profiler_alloc(s) = occursin("Profile.Allocs", sprint(show, getfield(s, :type)))

# Only tag a hotspot when its own frame appears on an unstable line, not the whole edge.
function _unstable_at(cwts::String, func::String)
    isempty(func) && return false
    for line in split(cwts, '\n')
        (occursin("::Any", line) || occursin("Core.Box", line)) || continue
        func in split(line, r"[^A-Za-z0-9_!]+") && return true
    end
    return false
end

function _tags(cwts::String, typ::String, func::String, x)
    tags = String[]
    (occursin("apply_generic", func) || _unstable_at(cwts, func)) && push!(tags, "[DYN]")
    occursin("gc", lowercase(func)) && push!(tags, "[GC]")
    et = eltype(x)
    et <: AbstractFloat &&
        et !== Float64 &&
        occursin("Float64", typ) &&
        push!(tags, "[PROMO]")
    return join(unique(tags), " ")
end

function format_digest(
    id::Symbol,
    src::Symbol,
    dst::Symbol,
    t::Float64,
    allocs::Integer,
    bytes::Integer,
    path_share::Float64,
    n::Integer,
    rate::Float64,
    files::Vector{String},
    hotspots::Vector{Hotspot};
    tail::Tuple{Float64,Float64} = (0.0, 0.0),
)
    io = IOBuffer()
    println(
        io,
        "@edge :",
        id,
        " (",
        src,
        "->",
        dst,
        ") path=",
        round(Int, path_share),
        "% time=",
        _fmt_time(t),
        " allocs=",
        _fmt_count(allocs),
        " bytes=",
        _fmt_bytes(bytes),
        " [N=",
        n,
        " rate=",
        rate,
        "]",
    )
    for (i, f) in enumerate(files)
        print(io, "@", i, "=", f, i == length(files) ? "\n" : " ")
    end
    isempty(files) && println(io)
    if !isempty(hotspots)
        print(io, "L ")
        for (i, h) in enumerate(hotspots)
            i == 1 || print(io, " | ")
            print(io, round(Int, h.tpercent), "%t ", round(Int, h.bpercent), "%b ", h.loc)
        end
        println(io)
    end
    println(
        io,
        "H t%    b%    type                      loc             func          <- origin",
    )
    for h in hotspots
        typecol = isempty(h.tags) ? h.typ : h.typ * " " * h.tags
        println(
            io,
            "  ",
            rpad(round(h.tpercent; digits = 1), 6),
            rpad(round(h.bpercent; digits = 1), 6),
            rpad(typecol, 26),
            rpad(h.loc, 16),
            rpad(h.func, 14),
            "<- ",
            h.origin,
        )
    end
    (tail[1] > 0 || tail[2] > 0) && println(
        io,
        "+",
        round(tail[1]; digits = 1),
        "%t +",
        round(tail[2]; digits = 1),
        "%b tail",
    )
    return String(take!(io))
end
