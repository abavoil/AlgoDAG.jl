using AlgoDAG
using Documenter
using DocumenterVitepress

DocMeta.setdocmeta!(AlgoDAG, :DocTestSetup, :(using AlgoDAG); recursive = true)

# DocumenterVitepress's stock theme and plugins are intentional: this project
# ships no custom `.vitepress/` overrides, logo or favicon, so the "substituting
# default" / "skipping replacement" build messages are expected, not a broken
# setup. `docs/package.json` is checked in with the exact default VitePress
# dependencies so the build needs no substitution there. See CONTRIBUTING.md.

makedocs(;
    modules = [AlgoDAG],
    checkdocs = :exports,
    authors = "abavoil",
    sitename = "AlgoDAG.jl",
    format = DocumenterVitepress.MarkdownVitepress(
        repo = "github.com/abavoil/AlgoDAG.jl",
        devbranch = "main",
        devurl = "dev",
    ),
    pages = [
        "Home" => "index.md",
        "Examples" => [
            "Overview" => "example.md",
            "Advent of Code" => "example_aoc.md",
            "Mixed precision" => "example_mixed_precision.md",
            "Self tuning of AlgoDAG.jl" => "example_self_tuning.md",
        ],
        "Reference" => [
            "API" => "api.md",
            "Guarantees" => "guarantees.md",
            "Mathematics and references" => "mathematics.md",
        ],
        "For AI agents" => "for_ai_agents.md",
    ],
)

# Docs are deployed by .github/workflows/Docs.yml on merge to main, which runs
# makedocs and publishes docs/build/1 with peaceiris/actions-gh-pages.
