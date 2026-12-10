#!/usr/bin/env julia
# Formatter gate for `make check`. Mirrors CI's `fast` job: `format("."; overwrite=false)`.
# JuliaFormatter is loaded from the cached scratch env tmp/fmt-env, never from the
# package env, so Project.toml and Manifest.toml stay untouched.
using JuliaFormatter

const ROOT = normpath(joinpath(@__DIR__, ".."))
cd(ROOT)

const SHEBANG = r"^#!\s*/.*\bjulia[0-9.-]*\b"

# The same files CI's recursive `format(".")` reaches: Julia files plus Julia-shebang
# scripts, skipping symlinks. (.JuliaFormatter.toml declares no `ignore` patterns.)
function formattable_files(dir::AbstractString)
    found = String[]
    for entry in readdir(dir; join = true)
        ispath(entry) || continue
        islink(entry) && continue
        if isfile(entry)
            has_shebang = try
                occursin(SHEBANG, readline(entry))
            catch
                false
            end
            if endswith(entry, ".jl") || has_shebang
                push!(found, entry)
            end
        elseif isdir(entry)
            append!(found, formattable_files(entry))
        end
    end
    return found
end

if "--fix" in ARGS
    JuliaFormatter.format("."; overwrite = true)
    exit(0)
end

# Authoritative result: the exact call CI's Fast checks job makes.
JuliaFormatter.format("."; overwrite = false) && exit(0)

# Check mode failed: name the offending files so the message is actionable.
changed = String[]
for file in formattable_files(".")
    JuliaFormatter.format(file; overwrite = false) || push!(changed, file)
end
println(stderr, "ERROR: JuliaFormatter check failed. These files are not formatted:")
for file in changed
    println(stderr, "  ", relpath(file, ROOT))
end
isempty(changed) && println(stderr, "  (none identified; check the parse warnings above)")
println(stderr, "Fix: run `make fmt`, then re-run `make check`.")
exit(1)
