"""    to_mermaid(dag, res) -> String

Render a tuned DAG as a Mermaid `flowchart LR`. Each edge with a recorded
timing is labelled with its measured time and its bytes plus allocation count;
edges without a timing are drawn unlabelled. Thick arrows (`==>`) mark the
winning path in `res.path`.

```julia
s = to_mermaid(dag, res)
write("dag.md", "```mermaid\\n" * s * "```\\n")
```
"""
function to_mermaid(dag::ChoiceDAG, res::TuneResult)::String
    ids = Dict(n => "n$i" for (i, n) in enumerate(dag.nodes))
    winners = Set(res.path)
    io = IOBuffer()
    println(io, "flowchart LR")
    println(io, "    %% ==> marks edges in the winning path")
    for n in dag.nodes
        println(io, "    ", ids[n], "[\"", _mermaid_escape(String(n)), "\"]")
    end
    for id in sort!(collect(keys(dag.edges)); by = String)
        e = dag.edges[id]
        src, dst = ids[e.src], ids[e.dst]
        label = _edge_label(id, res)
        if label === nothing
            println(io, id in winners ? "    $src ==> $dst" : "    $src --> $dst")
        elseif id in winners
            println(io, "    $src == \"$label\" ==> $dst")
        else
            println(io, "    $src -- \"$label\" --> $dst")
        end
    end
    return String(take!(io))
end

# Node labels are double-quoted Mermaid strings; encode characters that would end
# the label or introduce markup so any NodeId renders as literal text.
function _mermaid_escape(s::AbstractString)::String
    return replace(
        String(s),
        "#" => "#35;",
        "\\" => "#92;",
        "\"" => "#quot;",
        "<" => "#60;",
        ">" => "#62;",
        "\r\n" => "<br/>",
        "\n" => "<br/>",
        "\r" => "<br/>",
    )
end

const _TIME_SCALES = (1e-9, 1e-6, 1e-3, 1.0)
const _TIME_UNITS = ("ns", "μs", "ms", "s")
const _BYTE_SCALES = ntuple(i -> 1024.0^(i - 1), 6)
const _BYTE_UNITS = ("B", "kB", "MB", "GB", "TB", "PB")
const _COUNT_SCALES = ntuple(i -> 1000.0^(i - 1), 6)
const _COUNT_UNITS = ("", "k", "M", "G", "T", "P")

# Pick the largest unit whose scale fits the value; counts stay integral below 1000.
function _scaled(value::Real, scales::Tuple, units::Tuple; decimals::Int = 1)
    i = 1
    while i < length(scales) && value >= scales[i+1]
        i += 1
    end
    v = value / scales[i]
    digits = i == 1 && decimals == 0 ? 0 : 1
    number = digits == 0 ? string(round(Int, v)) : string(round(v; digits))
    return isempty(units[i]) ? number : number * " " * units[i]
end

function _center(s::String, width::Int)
    pad = max(width - length(s), 0)
    left = pad ÷ 2
    return repeat(" ", left) * s * repeat(" ", pad - left)
end

function _edge_label(id::EdgeId, res::TuneResult)
    haskey(res.timings, id) || return nothing
    time = _scaled(res.timings[id], _TIME_SCALES, _TIME_UNITS)
    memory = _scaled(res.bytes[id], _BYTE_SCALES, _BYTE_UNITS)
    allocs = _scaled(res.allocations[id], _COUNT_SCALES, _COUNT_UNITS; decimals = 0)
    memory_line = memory * " (" * allocs * ")"
    width = max(length(time), length(memory_line))
    return _center(time, width) * "<br/>" * _center(memory_line, width)
end
