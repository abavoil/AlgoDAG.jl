"""    semantic_equal(a, b; rtol=1e-8, atol=1e-10) -> Bool

Compare two values for *semantic* equality: numbers of different types with equal values are equal, floats use a tolerance, and arrays/tuples/dicts are compared recursively. `Bool` and a plain number are different kinds and are never equal. NaN equals NaN; `missing` equals `missing`.

```julia
semantic_equal(1, 1.0)                      # true
semantic_equal([1, 2], [1.0, 2.0])          # true
semantic_equal(0.1 + 0.2, 0.3)              # true
```
"""
function semantic_equal(a::Number, b::Number; rtol::Real = 1e-8, atol::Real = 1e-10)
    (a isa Bool) != (b isa Bool) && return false
    if a isa AbstractFloat || b isa AbstractFloat
        (isnan(a) && isnan(b)) && return true
        return isapprox(a, b; rtol = rtol, atol = atol)
    end
    return a == b
end

semantic_equal(a::Missing, b::Missing; kwargs...) = true

function semantic_equal(a, b; rtol::Real = 1e-8, atol::Real = 1e-10)
    a === b && return true
    if a isa AbstractArray && b isa AbstractArray
        axes(a) == axes(b) || return false
        return all(semantic_equal(x, y; rtol, atol) for (x, y) in zip(a, b))
    elseif (a isa Tuple) && (b isa Tuple)
        length(a) == length(b) || return false
        return all(semantic_equal(a[i], b[i]; rtol, atol) for i in eachindex(a))
    elseif (a isa NamedTuple) && (b isa NamedTuple)
        keys(a) == keys(b) || return false
        return all(
            semantic_equal(getfield(a, k), getfield(b, k); rtol, atol) for k in keys(a)
        )
    elseif (a isa Dict) && (b isa Dict)
        length(a) == length(b) || return false
        for (k, v) in a
            haskey(b, k) || return false
            semantic_equal(v, b[k]; rtol, atol) || return false
        end
        return true
    elseif (a isa AbstractSet) && (b isa AbstractSet)
        return isequal(a, b)
    elseif a isa Missing || b isa Missing
        return false
    end
    return a == b
end
