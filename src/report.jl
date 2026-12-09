"""    report_markdown(res, beginner; dag) -> String

Render a Markdown report comparing the beginner implementation with the tuned
path: a time/allocations/bytes table, the winning [`EdgeId`](@ref)s and the
Mermaid `flowchart` from [`to_mermaid`](@ref).

`beginner` is a `NamedTuple` with `time` (seconds), `allocs` and `bytes` fields,
for example `(; b.time, b.allocs, b.bytes)` from a Chairmarks sample. The tuned
side is read from `res`: `estimated_time` plus the allocations and bytes of the
edges in `res.path`.
"""
function report_markdown(res::TuneResult, beginner::NamedTuple; dag::ChoiceDAG)::String
    tuned_time = res.estimated_time
    tuned_allocs = sum(res.allocations[id] for id in res.path; init = 0)
    tuned_bytes = sum(res.bytes[id] for id in res.path; init = 0)
    us(t) = round(t * 1e6; digits = 2)
    io = IOBuffer()
    println(io, "# Beginner vs tuned report")
    println(io)
    println(io, "| | beginner | tuned |")
    println(io, "|---|---:|---:|")
    println(io, "| time (µs) | ", us(beginner.time), " | ", us(tuned_time), " |")
    println(io, "| allocations | ", round(Int, beginner.allocs), " | ", tuned_allocs, " |")
    println(io, "| bytes | ", round(Int, beginner.bytes), " | ", tuned_bytes, " |")
    println(io)
    speedup =
        isfinite(tuned_time) && tuned_time > 0 ?
        round(beginner.time / tuned_time; digits = 1) : nothing
    println(
        io,
        "Speedup: ",
        speedup === nothing ? "n/a (tuned time is zero or non-finite)" :
        string(speedup, "x faster"),
    )
    println(io)
    println(io, "Winning edges: ", join(["`$(id)`" for id in res.path], ", "))
    println(io)
    println(io, "```mermaid")
    print(io, to_mermaid(dag, res))
    println(io, "```")
    return String(take!(io))
end
