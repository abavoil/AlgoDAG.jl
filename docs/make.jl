using AlgoDAG
using Documenter
using DocumenterVitepress

DocMeta.setdocmeta!(AlgoDAG, :DocTestSetup, :(using AlgoDAG); recursive = true)

makedocs(;
    modules = [AlgoDAG],
    checkdocs = :exports,
    doctest = false,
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
        "Reference" => ["API" => "api.md", "Guarantees" => "guarantees.md"],
        "For AI agents" => "for_ai_agents.md",
    ],
)

if haskey(ENV, "DOCUMENTER_KEY")
    DocumenterVitepress.deploydocs(;
        repo = "github.com/abavoil/AlgoDAG.jl",
        target = joinpath(@__DIR__, "build"),
        branch = "gh-pages",
        devbranch = "main",
        push_preview = true,
    )
end
