#!/usr/bin/env julia
# Formatter gate for `make check` and `make fmt`.
#
# Scope is `git ls-files -z -- '*.jl'`: exactly the Julia files CI sees in a fresh
# checkout. There is no filesystem walk, so scratch trees, ignored directories and
# other worktrees can never be checked or rewritten. JuliaFormatter comes from the
# cached scratch env tmp/fmt-env, never from the package env.
using JuliaFormatter

println("JuliaFormatter version: ", Base.pkgversion(JuliaFormatter))

const ROOT = normpath(joinpath(@__DIR__, ".."))
cd(ROOT)

const FIX = "--fix" in ARGS
const REQUIRED_FILE = "src/AlgoDAG.jl"

function tracked_files()
    out = IOBuffer()
    cmd = Cmd(["git", "ls-files", "-z", "--", "*.jl"])
    if !success(pipeline(cmd; stdout = out, stderr = stderr))
        println(
            stderr,
            "ERROR: `git ls-files -z -- '*.jl'` failed; refusing to skip the formatter check.",
        )
        exit(2)
    end
    files = split(String(take!(out)), '\0'; keepempty = false)
    if isempty(files) || !(REQUIRED_FILE in files)
        println(
            stderr,
            "ERROR: unexpected tracked Julia file set (expected $(REQUIRED_FILE)); refusing to skip the formatter check.",
        )
        exit(2)
    end
    return files
end

files = tracked_files()
# The empty ignore list stops a config pattern from silently dropping a tracked file.
ok = JuliaFormatter.format(files; overwrite = FIX, ignore = String[])
if FIX
    exit(0)
end
ok && exit(0)

changed = String[]
for file in files
    JuliaFormatter.format(file; overwrite = false, ignore = String[]) ||
        push!(changed, file)
end
println(stderr, "ERROR: JuliaFormatter check failed. These files are not formatted:")
for file in changed
    println(stderr, "  ", file)
end
isempty(changed) && println(stderr, "  (none identified; check the parse warnings above)")
println(stderr, "Fix: run `make fmt`, then re-run `make check`.")
exit(1)
