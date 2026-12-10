#!/usr/bin/env julia
# Formatter gate for `make check` and `make fmt`.
#
# Scope = every tracked file for which JuliaFormatter.is_formattable_file is true:
# the same set CI's `format(".")` reaches in a fresh checkout, including Julia
# shebang scripts. There is no hand-written extension list and no filesystem walk,
# so scratch trees and other worktrees cannot be checked or rewritten. JuliaFormatter
# comes from the cached scratch env tmp/fmt-env, never from the package env.
using JuliaFormatter

println("JuliaFormatter version: ", Base.pkgversion(JuliaFormatter))

const ROOT = normpath(joinpath(@__DIR__, ".."))
cd(ROOT)

const FIX = "--fix" in ARGS
const REQUIRED_FILE = "src/AlgoDAG.jl"

function tracked_formattable_files()
    out = IOBuffer()
    cmd = Cmd(["git", "ls-files", "-z"])
    if !success(pipeline(cmd; stdout = out, stderr = stderr))
        println(
            stderr,
            "ERROR: `git ls-files -z` failed; refusing to skip the formatter check.",
        )
        exit(2)
    end
    files = String[]
    for path in split(String(take!(out)), '\0'; keepempty = false)
        # An unstaged deletion stays in the index but is absent from disk; skip it.
        isfile(path) || continue
        islink(path) && continue  # CI's `format(".")` skips symlinks too
        formattable = try
            JuliaFormatter.is_formattable_file(path)
        catch
            false
        end
        formattable && push!(files, path)
    end
    if isempty(files) ||
       !(REQUIRED_FILE in files) ||
       !JuliaFormatter.is_formattable_file(REQUIRED_FILE)
        println(
            stderr,
            "ERROR: unexpected tracked file set (expected $(REQUIRED_FILE) present and formattable); refusing to skip the formatter check.",
        )
        exit(2)
    end
    return files
end

files = tracked_formattable_files()
# Override any config `ignore` so a pattern can never silently drop a tracked file.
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
