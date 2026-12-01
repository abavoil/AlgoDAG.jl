using Test
using Aqua
using AlgoDAG

@testset "AlgoDAG.jl" begin
    @testset "graph" begin
        dag = ChoiceDAG(:lines)
        add_edge!(dag, :parse, :lines, :vecs, length)
        add_edge!(dag, :sort, :vecs, :sorted, identity)
        @test dag.nodes == [:lines, :vecs, :sorted]
        @test haskey(dag.edges, :parse)
        @test is_acyclic(dag)
        @test_throws ArgumentError add_edge!(dag, :parse, :vecs, :other, length)
        @test length(dag.adj[:lines]) == 1
    end

    @testset "CompiledPlan" begin
        dag = ChoiceDAG(:start)
        add_edge!(dag, :inc, :start, :mid, x -> x + 1)
        add_edge!(dag, :dbl, :mid, :end, x -> 2x)
        plan = compile_plan(dag, [:inc, :dbl])
        @test plan(3) == 8
        @test @inferred plan(3) == 8
    end

    Aqua.test_all(AlgoDAG)
end
