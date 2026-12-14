module ExampleAOCData

using Random

export make_data, write_data

"""Generate `n` deterministic random "left    right" input lines."""
function make_data(n::Integer; seed::Integer = 1, maxval::Integer = 10_000)
    rng = MersenneTwister(seed)
    lines = Vector{String}(undef, n)
    for i = 1:n
        lines[i] = string(rand(rng, 1:maxval), "    ", rand(rng, 1:maxval))
    end
    return lines
end

"""Write the regenerated test and real input files into `dir`."""
function write_data(
    dir::AbstractString;
    n::Integer = 500,
    seed::Integer = 1,
    testn::Integer = 6,
    testseed::Integer = 7,
    testmax::Integer = 8,
)
    mkpath(dir)
    open(joinpath(dir, "data.txt"), "w") do io
        foreach(l -> println(io, l), make_data(n; seed))
    end
    open(joinpath(dir, "data_test.txt"), "w") do io
        foreach(l -> println(io, l), make_data(testn; seed = testseed, maxval = testmax))
    end
    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    write_data(joinpath(@__DIR__, "data"))
end

end # module ExampleAOCData
