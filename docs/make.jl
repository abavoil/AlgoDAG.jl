using AlgoDAG
using Documenter
using DocumenterVitepress

DocMeta.setdocmeta!(AlgoDAG, :DocTestSetup, :(using AlgoDAG); recursive = true)

makedocs(;
    modules = [AlgoDAG],
    authors = "abavoil",
    sitename = "AlgoDAG.jl",
    format = DocumenterVitepress.MarkdownVitepress(
        repo = "github.com/abavoil/AlgoDAG.jl",
        devbranch = "main",
        devurl = "dev",
    ),
    pages = [
        "Home" => "index.md",
        "Example" => "example.md",
        "Use cases" => "usecases.md",
        "Guarantees" => "guarantees.md",
        "API" => "api.md",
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
