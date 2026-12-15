using Test
using Aqua
using JET
using AlgoDAG
using TOML

# Measurement stub for the tie-break test: every reported sample is identical,
# so only bytes, allocations and EdgeId can decide between alternatives.
struct _TieEdge <: Function
    bytes::Int
    allocs::Int
end
(e::_TieEdge)(x) = x
AlgoDAG.measure_edge(e::_TieEdge, x; mutates::Bool, seconds::Float64) =
    (time = 1e-6, allocs = e.allocs, bytes = e.bytes)

# Measurement stub with a fixed time too, for trade-offs that must not jitter.
struct _FixedEdge <: Function
    time::Float64
    bytes::Int
    allocs::Int
end
(e::_FixedEdge)(x) = x
AlgoDAG.measure_edge(e::_FixedEdge, x; mutates::Bool, seconds::Float64) =
    (time = e.time, allocs = e.allocs, bytes = e.bytes)

# Stands in for BenchmarkTools, which also exports `tune!` from a user startup.jl.
module StandInBenchmarkTools
export tune!
tune!(args...; kwargs...) = :benchmarktools
end
using .StandInBenchmarkTools

@testset "AlgoDAG.jl" begin
    @testset "unqualified tune_dag! alongside a competing tune! export" begin
        @test :tune_dag! in names(AlgoDAG)
        @test !(:tune! in names(AlgoDAG))
        @test isdefined(AlgoDAG, :tune!)
        @test Main.tune_dag! === AlgoDAG.tune_dag!
        @test isdefined(Main, :tune!)
        @test Main.tune! === StandInBenchmarkTools.tune!
    end

    @testset "deprecated tune! alias stays callable" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :only, :x, :y, identity)
        res = AlgoDAG.tune!(dag, :y, [1]; seconds_per_edge = 0.001)
        @test res isa TuneResult
        @test res.path == [:only]
    end

    @testset "compile_plan docstring attaches to compile_plan, not _barrier" begin
        plan_doc = string(Base.Docs.doc(AlgoDAG.compile_plan))
        barrier_doc = string(Base.Docs.doc(AlgoDAG._barrier))
        @test occursin("compile_plan", plan_doc)
        @test occursin("Build a zero-overhead plan", plan_doc)
        @test !occursin("Build a zero-overhead plan", barrier_doc)

        tune_doc = string(Base.Docs.doc(AlgoDAG.tune_dag!))
        # The signature already lists every keyword; only the prose documents them.
        prose = last(split(tune_doc, "```"; limit = 3))
        prose_lines = split(prose, '\n')
        keyword_details = Dict(
            :plan_path => "TOML path",
            :test_input => "defaults to `nothing`",
            :expected_test => "requires `test_input`",
            :seconds_per_edge => "0.05",
            :verify_all_edges => "default `true`",
            :equivalent => "replacing [`semantic_equal`]",
            :rtol => "rtol`/`atol`",
            :atol => "rtol`/`atol`",
            :type_warning => "emit a `type_warning` (`:warn`",
            :max_pareto => "default 32",
            :time_tol => "default `0.01`",
        )
        @test sort(collect(keys(keyword_details))) ==
              sort(Base.kwarg_decl(first(methods(tune_dag!))))
        for (kw, detail) in keyword_details
            @test any(l -> occursin(string(kw), l) && occursin(detail, l), prose_lines)
        end
        @test occursin("ArgumentError", tune_doc)

        readme = read(joinpath(@__DIR__, "..", "README.md"), String)
        @test any(
            l -> occursin("Verifies that all alternatives", l) && occursin("test_input", l),
            split(readme, '\n'),
        )
    end

    @testset "time_tol near-tie winner selection (#64)" begin
        opt(p, t, b, a) = ParetoOption(p, t, b, a)
        fast = opt([:fast], 1.0, 100_000, 100)

        # 0.4% apart: the byte-light path wins.
        near = [fast, opt([:lean], 1.004, 100, 10)]
        @test AlgoDAG._select_winner(near, 1.0, 0.01).path == [:lean]
        @test AlgoDAG._select_winner(near, 1.0, 0.01).time == 1.004

        # 1.5% apart: the fastest path wins.
        @test AlgoDAG._select_winner([fast, opt([:lean], 1.015, 100, 10)], 1.0, 0.01).path ==
              [:fast]

        # The boundary is inclusive.
        @test AlgoDAG._select_winner([fast, opt([:edge], 1.01, 100, 10)], 1.0, 0.01).path ==
              [:edge]

        # Resolved ties fall through bytes -> allocations -> steps -> edge ids.
        @test AlgoDAG._select_winner(
            [opt([:many], 1.0, 100, 9), opt([:few], 1.0, 100, 2)],
            1.0,
            0.01,
        ).path == [:few]
        @test AlgoDAG._select_winner(
            [opt([:long, :path], 1.0, 100, 2), opt([:short], 1.0, 100, 2)],
            1.0,
            0.01,
        ).path == [:short]
        @test AlgoDAG._select_winner(
            [opt([:b], 1.0, 100, 2), opt([:a], 1.0, 100, 2)],
            1.0,
            0.01,
        ).path == [:a]

        # time_tol = 0 keeps the exact-time ordering.
        three = [opt([:slow], 1.02, 1, 1), fast, opt([:mid], 1.01, 2, 2)]
        @test AlgoDAG._select_winner(three, 1.0, 0.0).path == [:fast]

        # No candidate (capped frontier dropped the fastest) selects nothing.
        @test AlgoDAG._select_winner([opt([:slow], 2.0, 1, 5)], 1.0, 0.01) === nothing
    end

    @testset "time_tol near-ties survive tolerant pruning (#64)" begin
        opt(p, t, b, a) = ParetoOption(p, t, b, a)
        fast_high_id = opt([:b], 1.0, 100, 10)
        slow_low_id = opt([:a], 1.004, 100, 10)

        # A 0.4% gap is inside the tolerance: neither label dominates the other,
        # so both survive regardless of arrival order and the lower id wins.
        for labels in ([fast_high_id, slow_low_id], [slow_low_id, fast_high_id])
            pruned = AlgoDAG._prune(labels, 0.01)
            @test Set(p.path for p in pruned) == Set([[:b], [:a]])
            @test AlgoDAG._select_winner(pruned, 1.0, 0.01).path == [:a]
        end

        # Outside the tolerance, the faster label dominates and survives alone.
        far = AlgoDAG._prune([opt([:b], 1.0, 100, 10), opt([:a], 1.015, 100, 10)], 0.01)
        @test length(far) == 1 && far[1].path == [:b]

        # time_tol = 0 reproduces the old exact-time frontier bit for bit.
        old_prune(labels) = begin
            kept = ParetoOption[]
            for a in sort(labels; by = AlgoDAG._pareto_key)
                dominated = false
                for b in labels
                    b === a && continue
                    if b.time <= a.time &&
                       b.bytes <= a.bytes &&
                       b.allocs <= a.allocs &&
                       (b.time < a.time || b.bytes < a.bytes || b.allocs < a.allocs)
                        dominated = true
                        break
                    end
                end
                dominated || push!(kept, a)
            end
            kept
        end
        mixed = [
            opt([:a], 1.0, 100, 5),
            opt([:b], 1.0, 80, 9),
            opt([:c], 1.001, 80, 5),
            opt([:d], 2.0, 50, 2),
            opt([:e], 0.5, 200, 20),
        ]
        @test AlgoDAG._prune(mixed, 0.0) == old_prune(mixed)

        # Tolerant dominance is irreflexive and transitive, so pruning is a
        # strict partial order rather than an order-dependent heuristic.
        x = opt([:x], 1.0, 80, 3)
        y = opt([:y], 1.011, 90, 4)
        z = opt([:z], 1.022, 100, 5)
        @test !AlgoDAG._dominates(x, x, 0.01)
        @test AlgoDAG._dominates(x, y, 0.01) && AlgoDAG._dominates(y, z, 0.01)
        @test AlgoDAG._dominates(x, z, 0.01)
        @test !AlgoDAG._dominates(z, x, 0.01)

        # Capping still reserves the byte/allocation extremes after tolerant pruning.
        capped = AlgoDAG._cap_labels(
            AlgoDAG._prune(
                [
                    opt([:fast], 1.0, 1000, 9),
                    opt([:lean], 1.004, 10, 2),
                    opt([:slow], 2.0, 1, 5),
                ],
                0.01,
            ),
            2,
        )
        @test Set(p.path for p in capped) == Set([[:lean], [:slow]])
    end

    @testset "time_tol winner is stable in equal-byte tuning (#64)" begin
        times = Dict(:a => 1.004e-6, :b => 1e-6)
        for order in ([:b, :a], [:a, :b])
            dag = ChoiceDAG(:x)
            for id in order
                add_edge!(dag, id, :x, :y, _FixedEdge(times[id], 128, 4))
            end
            res = tune_dag!(dag, :y, 0; seconds_per_edge = 0.001)
            @test res.path == [:a]
            exact = tune_dag!(dag, :y, 0; time_tol = 0.0, seconds_per_edge = 0.001)
            @test exact.path == [:b]
        end
    end

    @testset "time_tol integrates with tuning, plans and validation (#64)" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :quick, :x, :y, _FixedEdge(1e-6, 1_000_000, 100))
        add_edge!(dag, :lean, :x, :y, _FixedEdge(1.004e-6, 128, 4))
        plan_file = joinpath(mktempdir(), "plan.toml")
        res = tune_dag!(dag, :y, 0; plan_path = plan_file, seconds_per_edge = 0.001)
        @test res.path == [:lean]
        @test res.estimated_time == 1.004e-6
        @test [p.path for p in res.pareto] == [[:quick], [:lean]]
        @test best_plan(res) == [:lean]
        saved = TOML.parsefile(plan_file)
        @test saved["edges"] == ["lean"]
        @test saved["estimated_total_seconds"] == res.estimated_time

        exact = tune_dag!(dag, :y, 0; time_tol = 0.0, seconds_per_edge = 0.001)
        @test exact.path == [:quick]
        @test exact.estimated_time == 1e-6
        @test [p.path for p in exact.pareto] == [p.path for p in res.pareto]

        err = try
            tune_dag!(dag, :y, 0; time_tol = -0.1, seconds_per_edge = 0.001)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test occursin("time_tol must be >= 0", sprint(showerror, err))
    end

    @testset "near-tie documentation matches time_tol behaviour (#64)" begin
        page = read(joinpath(@__DIR__, "..", "docs", "src", "guarantees.md"), String)
        # Isolate the caveat so existing tie/plan prose cannot satisfy the assertions.
        section = last(split(page, "## Measurement noise floor"; limit = 2))
        section = first(split(section, "\n## "; limit = 2))
        @test occursin("re-measures every edge with Chairmarks", section) &&
              occursin("not reproducible between runs", section)
        @test occursin("within roughly 1%", section) &&
              occursin("measurement noise", section)
        @test occursin("`time_tol = 0.01`", section) && occursin(
            "fewer bytes, then fewer allocations, then fewer steps, then lower edge ids",
            section,
        )
        @test occursin("exactly at", section) &&
              occursin("can still flip", section) &&
              occursin("not a proof of stability", section)
        @test occursin(
            "_pareto_key(p::ParetoOption) = (p.time, p.bytes, p.allocs, p.path)",
            section,
        )
        @test occursin("Commit the plan", section) &&
              occursin("stability matters more than the last percent", section)

        tune_doc = string(Base.Docs.doc(AlgoDAG.tune_dag!))
        @test occursin("time_tol", tune_doc) &&
              occursin("relative tolerance for near-ties", tune_doc)
        @test occursin("winning edge path", string(Base.Docs.doc(TuneResult)))
    end

    @testset "mathematics and references page is wired into the docs" begin
        docsrc = joinpath(@__DIR__, "..", "docs", "src")
        page = joinpath(docsrc, "mathematics.md")
        @test isfile(page)
        maker = read(joinpath(@__DIR__, "..", "docs", "make.jl"), String)
        @test occursin("\"Mathematics and references\" => \"mathematics.md\"", maker)
        @test occursin("\"Reference\" => [", maker)
    end

    @testset "mathematics and references page keeps its caveat and references" begin
        page = joinpath(@__DIR__, "..", "docs", "src", "mathematics.md")
        text = isfile(page) ? read(page, String) : ""
        @test occursin("https://github.com/abavoil/AlgoDAG.jl/issues/87", text)
        @test occursin("must not be implemented without an explicit request", text)
        @test occursin("implemented opportunistically", text)
        @test occursin("FFTW", text)
        @test occursin("Neyman", text)
        @test occursin("OCBA", text)
    end

    @testset "graph" begin
        dag = ChoiceDAG(:lines)
        add_edge!(dag, :parse, :lines, :vecs, identity)
        add_edge!(dag, :sort, :vecs, :sorted, identity)
        @test dag.nodes == [:lines, :vecs, :sorted]
        @test haskey(dag.edges, :parse)
        @test is_acyclic(dag)
        @test_throws ArgumentError add_edge!(dag, :parse, :vecs, :other, length)
        @test length(dag.adj[:lines]) == 1
    end

    @testset "reachability delegates to Graphs.bfs_tree" begin
        # Reachability is a refactor of graph.jl, so behaviour alone cannot fail
        # before the change: assert the traversal is delegated, not hand-rolled.
        src = read(joinpath(@__DIR__, "..", "src", "graph.jl"), String)
        @test occursin("Graphs.bfs_tree", src)
        @test !occursin("while !isempty(stack)", src)
    end

    @testset "reachability excludes disconnected nodes" begin
        # bfs_tree keeps every vertex of the graph, even unreachable ones.
        dag = ChoiceDAG(:start)
        add_edge!(dag, :connected, :start, :mid, identity)
        add_edge!(dag, :orphan, :orphan_src, :orphan_dst, identity)
        @test AlgoDAG._reachable_from(dag, :start) == Set([:start, :mid])
        @test AlgoDAG._can_reach(dag, :mid) == Set([:start, :mid])
        @test AlgoDAG._can_reach(dag, :orphan_dst) == Set([:orphan_src, :orphan_dst])
    end

    @testset "tune_dag! builds the Graphs representation once per call" begin
        # Behavioural: the graph-accepting helpers exist and agree with the
        # dag-accepting wrappers, so reusing a prebuilt graph changes no results.
        dag = ChoiceDAG(:start)
        add_edge!(dag, :connected, :start, :mid, identity)
        add_edge!(dag, :orphan, :orphan_src, :orphan_dst, identity)
        g = AlgoDAG._graph(dag)
        @test AlgoDAG._is_acyclic(g)
        @test AlgoDAG._reachable_from(g, dag, :start) ==
              AlgoDAG._reachable_from(dag, :start)
        @test AlgoDAG._can_reach(g, dag, :mid) == AlgoDAG._can_reach(dag, :mid)
        relevant = AlgoDAG._reachable_from(dag, :start)
        @test AlgoDAG._topo_order(g, dag, relevant) == AlgoDAG._topo_order(dag, relevant)

        # Structural: tune_dag! builds the graph once and passes it to every check.
        # Like the "delegates to Graphs.bfs_tree" test above, behaviour alone
        # cannot prove the four graph rebuilds are gone, so inspect the source.
        src = read(joinpath(@__DIR__, "..", "src", "tune.jl"), String)
        @test occursin("g = _graph(dag)", src)
        for call in (
            "is_acyclic(dag)",
            "_reachable_from(dag, ",
            "_can_reach(dag, ",
            "_topo_order(dag, ",
        )
            @test !occursin(call, src)
        end
    end

    @testset "measure_edge" begin
        m = measure_edge(identity, [1, 2, 3]; mutates = false, seconds = 0.01)
        @test m.time > 0
        @test m.allocs <= 1  # identity must not allocate
        @test m.bytes <= 64

        a = measure_edge(copy, [1, 2, 3]; mutates = false, seconds = 0.01)
        @test a.time > 0
        @test a.allocs > 0
        @test 3 * sizeof(Int) <= a.bytes < 1_000_000

        # A mutating edge times its deepcopy and cannot quantise to zero.
        ts = [measure_edge(identity, 1; mutates = true, seconds = 0.01).time for _ = 1:10]
        @test all(>(0), ts)
    end

    @testset "mutating plan allocations match execution" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :sorter, :x, :y, v -> (sort!(v); v); mutates = true)
        v = rand(1:1000, 64)
        res = tune_dag!(dag, :y, v; test_input = copy(v), seconds_per_edge = 0.01)
        plan = compile_plan(dag, res.path)
        x = copy(v)
        plan(x)  # compile before measuring
        reported = sum(res.bytes[id] for id in res.path)
        actual = @allocated plan(x)
        @test reported > 0
        @test abs(actual - reported) <= 0.1 * reported
    end

    @testset "verification" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :good, :x, :y, identity)
        add_edge!(dag, :bad, :x, :y, x -> x .+ 1)
        err = try
            tune_dag!(dag, :y, [1, 2]; test_input = [1, 2], seconds_per_edge = 0.001)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test occursin(":bad", sprint(showerror, err))

        dag2 = ChoiceDAG(:x)
        add_edge!(dag2, :only, :x, :y, identity)
        @test_throws ArgumentError tune_dag!(
            dag2,
            :y,
            [1];
            test_input = [1],
            expected_test = [9],
            seconds_per_edge = 0.001,
        )
    end

    @testset "tune_dag! validation and verification branches (#96)" begin
        # Invalid option values are rejected before any graph work is done.
        dag = ChoiceDAG(:x)
        add_edge!(dag, :only, :x, :y, _FixedEdge(1e-6, 16, 1))
        invalid_options = (
            ((; type_warning = :bogus), "type_warning"),
            ((; max_pareto = 0), "max_pareto"),
        )
        for (kwargs, name) in invalid_options
            err = try
                tune_dag!(dag, :y, [1]; seconds_per_edge = 0.001, kwargs...)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError
            @test occursin(name, sprint(showerror, err))
        end

        # A target must be a known node, and reachable from the start node.
        missing_err = try
            tune_dag!(dag, :absent, [1]; seconds_per_edge = 0.001)
            nothing
        catch e
            e
        end
        @test missing_err isa ArgumentError
        @test occursin("not in the DAG", sprint(showerror, missing_err))

        detached = ChoiceDAG(:x)
        add_edge!(detached, :ab, :a, :b, identity)  # :b exists but :x cannot reach it
        unreachable_err = try
            tune_dag!(detached, :b, [1]; seconds_per_edge = 0.001)
            nothing
        catch e
            e
        end
        @test unreachable_err isa ArgumentError
        @test occursin("unreachable", sprint(showerror, unreachable_err))

        # A non-finite measured time leaves the best distance at Inf.
        stalled = ChoiceDAG(:x)
        add_edge!(stalled, :never, :x, :y, _FixedEdge(Inf, 0, 0))
        no_path_err = try
            tune_dag!(stalled, :y, [1]; seconds_per_edge = 0.001)
            nothing
        catch e
            e
        end
        @test no_path_err isa ArgumentError
        @test occursin("no timed path", sprint(showerror, no_path_err))

        # `equivalent` replaces semantic_equal during verification, for better or worse.
        disagree = ChoiceDAG(:x)
        add_edge!(disagree, :id, :x, :y, identity)
        add_edge!(disagree, :bump, :x, :y, x -> x .+ 1)
        calls = Ref(0)
        strict(a, b) = (calls[] += 1; false)
        @test_throws ArgumentError tune_dag!(
            disagree,
            :y,
            [1, 2];
            test_input = [1, 2],
            equivalent = strict,
            seconds_per_edge = 0.001,
        )
        @test calls[] > 0
        permissive = tune_dag!(
            disagree,
            :y,
            [1, 2];
            test_input = [1, 2],
            equivalent = (a, b) -> true,
            seconds_per_edge = 0.001,
        )
        @test permissive isa TuneResult

        # `verify_all_edges=false` skips both alternatives and expected_test.
        skipped = Ref(0)
        skip_equivalent(a, b) = (skipped[] += 1; false)
        res = tune_dag!(
            disagree,
            :y,
            [1, 2];
            test_input = [1, 2],
            expected_test = [99],
            verify_all_edges = false,
            equivalent = skip_equivalent,
            seconds_per_edge = 0.001,
        )
        @test res isa TuneResult
        @test skipped[] == 0

        # The deprecated alias keeps its documented depwarn call. Runtime depwarn
        # can be disabled by Julia's JLOptions, so assert the emitted message in source.
        source = read(joinpath(@__DIR__, "..", "src", "tune.jl"), String)
        @test occursin("Base.depwarn(", source)
        @test occursin("`AlgoDAG.tune!` is deprecated; use `tune_dag!` instead", source)
    end

    @testset "tune and plan roundtrip" begin
        slow(x) = (sum(rand(1000)); x)  # RNG side effect keeps the work from being optimized away
        dag = ChoiceDAG(:x)
        add_edge!(dag, :slow, :x, :mid, slow)
        add_edge!(dag, :fast, :x, :mid, identity)
        add_edge!(dag, :last, :mid, :y, identity)
        path = joinpath(mktempdir(), "plan.toml")
        res = tune_dag!(
            dag,
            :y,
            [1, 2, 3];
            plan_path = path,
            test_input = [1, 2, 3],
            seconds_per_edge = 0.005,
        )
        @test res.path == [:fast, :last]
        @test res.estimated_time > 0
        @test haskey(res.timings, :slow)
        @test !isempty(res.pareto)
        @test best_plan(res) == [:fast, :last]
        @test length(best_plan(res; criterion = :pareto)) == length(res.pareto)
        saved = TOML.parsefile(path)
        @test all(
            p -> p["allocs"] == sum(saved["edge_allocations"][id] for id in p["edges"]),
            saved["pareto"],
        )

        plan = load_plan(dag, path)
        @test plan([1, 2, 3]) == [1, 2, 3]
        @test @inferred plan([1, 2, 3]) == [1, 2, 3]
        @test_opt plan([1, 2, 3])

        bad = joinpath(mktempdir(), "bad.toml")
        open(bad, "w") do io
            write(io, "start = \"x\"\ntarget = \"y\"\nedges = [\"missing\"]\n")
        end
        @test_throws ArgumentError load_plan(dag, bad)
    end

    @testset "issue #110: setup/load dispatch findings are refined" begin
        # A pure inference refactor: behaviour alone cannot fail before the fix,
        # so pin the dispatch-removing annotations (as the bfs_tree test does)
        # and bound JET's optimizer report on the load path.
        src = read(joinpath(@__DIR__, "..", "src", "compile.jl"), String)
        @test occursin("return value::T", src)
        @test occursin("ids = EdgeId[]", src)
        @test occursin("ids::AbstractVector{EdgeId}", src)
        @test !occursin("all(s -> s isa AbstractString, edges)", src)

        dag = ChoiceDAG(:x)
        add_edge!(dag, :id, :x, :y, identity)
        plan_path = joinpath(mktempdir(), "plan.toml")
        tune_dag!(
            dag,
            :y,
            [1];
            plan_path = plan_path,
            test_input = [1],
            seconds_per_edge = 0.001,
        )

        # JET restricted to AlgoDAG code: 17 load-path dispatch sites before the
        # annotations, 9 after (the remainder are inherent: compile_plan's
        # heterogeneous Function tuple and TOML's abstract array/string values).
        # `target_modules` excludes stdlib recursion so the bound is stable.
        r = JET.report_opt(load_plan, (ChoiceDAG, String); target_modules = (AlgoDAG,))
        @test length(JET.get_reports(r)) <= 10
        data = Dict{String,Any}("edges" => ["id"], "target" => "y", "start" => "x")
        JET.@test_opt target_modules = (AlgoDAG,) AlgoDAG._plan_field(
            data,
            "plan.toml",
            "edges",
            Vector{String},
        )

        # Behaviour is preserved: wrong types are still rejected, and a saved
        # plan still loads and runs.
        @test_throws ArgumentError AlgoDAG._plan_field(data, "p", "edges", Int)
        @test load_plan(dag, plan_path)([1]) == [1]

        # The hot path is untouched: the loaded plan stays inferred and
        # allocation-free on top of the existing @test_opt gate.
        plan = load_plan(dag, plan_path)
        x = [1]
        plan(x)
        @test @inferred(plan(x)) == [1]
        @test @allocated(plan(x)) == 0
        @test_opt plan(x)
    end

    @testset "TuneResult show prints a sorted bottleneck table" begin
        shown = TuneResult(
            [:slow, :fast],
            1e-5,
            Dict(:slow => 8e-6, :fast => 1.5e-6, :idle => 0.5e-6),
            Dict(:slow => 7, :fast => 2, :idle => 1),
            Dict(:slow => 240, :fast => 16, :idle => 8),
            [
                ParetoOption([:slow, :fast], 1e-5, 256, 9),
                ParetoOption([:fast], 1.5e-6, 16, 2),
            ],
            :y,
            nothing,
        )
        s = sprint(show, MIME("text/plain"), shown)
        @test startswith(
            s,
            "TuneResult(target=y, path=[:slow, :fast], estimated_time=1.0e-5s)",
        )
        rows = [l for l in split(s, '\n') if occursin("%", l) && occursin("e-", l)]
        @test length(rows) == 3
        @test occursin(r"^  \*slow\s+8\.0e-6\s+80\.0%\s+7\s+240", rows[1])
        @test occursin(r"^  \*fast\s+1\.5e-6\s+15\.0%\s+2\s+16", rows[2])
        @test occursin(r"^   idle\s+5\.0e-7\s+5\.0%\s+1\s+8", rows[3])
        @test occursin("Pareto frontier: 2 option(s); default = [:slow, :fast]", s)
    end

    @testset "zero-edge plan loads as identity" begin
        dag = ChoiceDAG(:x)
        path = joinpath(mktempdir(), "identity.toml")
        tune_dag!(
            dag,
            :x,
            [1];
            plan_path = path,
            test_input = [1],
            expected_test = [1],
            seconds_per_edge = 0.001,
        )
        plan = load_plan(dag, path)
        @test plan([7]) == [7]
    end

    @testset "semantic equivalence" begin
        @test semantic_equal(1, 1.0)
        @test semantic_equal(1, 1 // 1)
        @test semantic_equal([1, 2], [1.0, 2.0])
        @test semantic_equal((1, 2), (1.0, 2.0))
        @test semantic_equal((a = 1,), (a = 1.0,))
        @test semantic_equal(Dict(:a => 1), Dict(:a => 1.0))
        @test semantic_equal(0.1 + 0.2, 0.3)
        @test semantic_equal(NaN, NaN)
        @test semantic_equal(missing, missing)
        @test semantic_equal(Set([1, 2]), Set([1.0, 2.0]))  # isequal, not isapprox
        @test !semantic_equal(Set([1, 2]), Set([1, 2, 3]))
        @test !semantic_equal(Set([0.1 + 0.2]), Set([0.3]))  # no tolerance for sets
        @test !semantic_equal(missing, 1)
        @test !semantic_equal(1, missing)
        @test !semantic_equal(true, 1)
        @test !semantic_equal([1], (1,))
        @test !semantic_equal(1.0, 1.01)

        dag = ChoiceDAG(:x)
        add_edge!(dag, :int_edge, :x, :y, identity)
        add_edge!(dag, :float_edge, :x, :y, x -> Float64.(x))
        @test_throws ArgumentError tune_dag!(
            dag,
            :y,
            [1, 2];
            test_input = [1, 2],
            type_warning = :error,
            seconds_per_edge = 0.001,
        )
        @test tune_dag!(
            dag,
            :y,
            [1, 2];
            test_input = [1, 2],
            type_warning = :none,
            seconds_per_edge = 0.001,
        ).path == [:int_edge]
    end

    @testset "release script staging" begin
        @test success(`bash $(joinpath(@__DIR__, "release_staging.sh"))`)
    end

    @testset "Preferences is not a direct dependency" begin
        project = TOML.parsefile(joinpath(@__DIR__, "..", "Project.toml"))
        @test !haskey(get(project, "deps", Dict()), "Preferences")
        @test !haskey(get(project, "compat", Dict()), "Preferences")
    end

    @testset "docs target instantiates docs env before rendering" begin
        out, err = IOBuffer(), IOBuffer()
        cmd = Cmd(Cmd(["make", "-n", "docs"]); dir = dirname(@__DIR__))
        @test success(pipeline(cmd; stdout = out, stderr = err))
        lines = collect(eachline(IOBuffer(String(take!(out)) * String(take!(err)))))
        instantiate = findfirst(
            l -> occursin("--project=docs", l) && occursin("Pkg.instantiate()", l),
            lines,
        )
        render = findfirst(l -> occursin("docs/make.jl", l), lines)
        @test instantiate !== nothing && render !== nothing && instantiate < render
    end

    @testset "issue #108 docs build defaults are intentional" begin
        root = dirname(@__DIR__)

        # No Node dependency manifest is checked in: DocumenterVitepress
        # substitutes its own default package.json at build time, and that
        # message is expected rather than a missing-asset defect.
        @test !isfile(joinpath(root, "docs", "package.json"))

        # Every expected build message is documented as intentional, including
        # the package.json substitution, so contributors can tell it apart
        # from a real regression.
        makejl = lowercase(read(joinpath(root, "docs", "make.jl"), String))
        @test occursin("intentional", makejl)
        @test occursin("package.json", makejl)
        contributing = lowercase(read(joinpath(root, "CONTRIBUTING.md"), String))
        @test occursin("package.json", contributing)
        @test occursin("vitepress", contributing)
        @test occursin("logo", contributing)
    end

    @testset "docs cross-page anchors resolve" begin
        docsrc = joinpath(dirname(@__DIR__), "docs", "src")
        for f in readdir(docsrc; join = true)
            endswith(f, ".md") || continue
            text = read(f, String)
            @test !occursin("#use-cases", text)
            @test !occursin("#3-the-dag-", text)
        end
        index = read(joinpath(docsrc, "index.md"), String)
        headings = filter(startswith("#"), collect(eachline(IOBuffer(index))))
        @test all(l -> !occursin("](", l), headings)
    end

    @testset "docs candidate blocks parse and example edge counts are exact" begin
        root = dirname(@__DIR__)
        docsrc = joinpath(root, "docs", "src")
        # Meta.parse alone defers "unexpected semicolon in tuple" until lowering.
        function has_syntax_error(ex)
            ex isa Expr || return false
            ex.head === :error && return true
            return any(has_syntax_error, ex.args)
        end
        fences = String[]
        for f in readdir(docsrc; join = true)
            endswith(f, ".md") || continue
            text = read(f, String)
            for m in eachmatch(r"```julia\n(.*?)```"s, text)
                push!(fences, m.captures[1])
                top = Meta.parseall(m.captures[1])
                @test !any(e -> has_syntax_error(Meta.lower(Main, e)), top.args)  # fence in $(basename(f))
            end
        end
        @test length(fences) >= 8  # guard against a vacuous pass

        # The tally printed next to the Mermaid DAG must add up to the real DAG.
        page = read(joinpath(docsrc, "example_aoc.md"), String)
        tally =
            only(filter(l -> occursin("17 edges:", l), collect(eachline(IOBuffer(page)))))
        words = Dict("one" => 1, "two" => 2, "three" => 3, "four" => 4, "five" => 5)
        counts =
            [words[m.match] for m in eachmatch(r"\b(?:one|two|three|four|five)\b", tally)]
        @test sum(counts) == 17
        src = read(joinpath(root, "examples", "example_aoc", "example_aoc.jl"), String)
        @test count(
            l -> startswith(l, "AlgoDAG.add_edge!(dag,"),
            collect(eachline(IOBuffer(src))),
        ) == 17

        # Every callable named in a candidate block must exist: defined right
        # there, defined by the source script, or a Base name available in Main.
        function defined_names(ex)
            out = Set{Symbol}()
            ex isa Expr || return out
            sig = ex.head === :function || ex.head === :(=) ? ex.args[1] : nothing
            if sig isa Expr && sig.head === :call && sig.args[1] isa Symbol
                push!(out, sig.args[1])  # only function definitions, not loop variables
            end
            for a in ex.args
                union!(out, defined_names(a))
            end
            return out
        end
        function called_names(ex)
            out = Set{Symbol}()
            ex isa Expr || return out
            if ex.head === :call && ex.args[1] isa Symbol
                name = ex.args[1]
                s = String(name)  # skip broadcast operators such as :.-
                if !isempty(s) && (isletter(first(s)) || first(s) == '_')
                    push!(out, name)
                end
            end
            for a in ex.args
                union!(out, called_names(a))
            end
            return out
        end
        source_defs = defined_names(Meta.parseall(src))
        @test :parse_split in source_defs
        @test :hist_dict in source_defs
        bodies = [m.captures[1] for m in eachmatch(r"```julia\n(.*?)```"s, page)]
        @test length(bodies) == 5
        for body in bodies
            ex = Meta.parseall(body)
            local_defs = defined_names(ex)
            calls = called_names(ex)
            @test !isempty(calls)
            for name in local_defs
                @test name in source_defs  # candidates must exist in the source DAG
            end
            for name in calls
                @test name in local_defs || name in source_defs || isdefined(Main, name)
            end
        end

        # day00's highlight must describe all nine of its edges.
        readme = read(joinpath(root, "examples", "README.md"), String)
        day00 = only(
            filter(l -> occursin("| `day00/` |", l), collect(eachline(IOBuffer(readme)))),
        )
        dcounts = [
            words[lowercase(m.match)] for
            m in eachmatch(r"\b(?:one|two|three|four|five)\b"i, day00)
        ]
        @test sum(dcounts) == 9
        dsrc = read(joinpath(root, "examples", "day00", "day00.jl"), String)
        @test count(
            l -> startswith(l, "AlgoDAG.add_edge!(dag,"),
            collect(eachline(IOBuffer(dsrc))),
        ) == 9
    end

    @testset "release requires VERSION" begin
        repo = dirname(@__DIR__)
        function make_release(args...)
            out, err = IOBuffer(), IOBuffer()
            cmd = Cmd(Cmd(["make", "-n", "release", args...]); dir = repo)
            ok = success(pipeline(cmd; stdout = out, stderr = err))
            return ok, String(take!(out)) * String(take!(err))
        end
        ok, out = make_release()
        @test !ok
        @test occursin("VERSION", out)
        ok, out = make_release("VERSION=0.3.2")
        @test ok
        @test occursin("scripts/release.sh 0.3.2", out)
        @test !occursin("0.3.0", out)
    end

    @testset "release test captures stdout and stderr separately" begin
        # Behaviour alone cannot fail before the fix: the shared-buffer race is
        # intermittent on Julia 1.10, so assert the helper's structure instead.
        src = read(@__FILE__, String)
        a = findfirst("@testset \"release requires VERSION\" begin", src)
        b = findfirst(
            "@testset \"release test captures stdout and stderr separately\" begin",
            src,
        )
        block = src[first(a):first(b)]
        @test !occursin("stdout = out, stderr = out", block)
        @test count("IOBuffer()", block) >= 2
    end

    @testset "expected_test requires test_input" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :bad, :x, :y, x -> x .+ 1)
        @test_throws ArgumentError tune_dag!(
            dag,
            :y,
            [1];
            expected_test = [9],
            seconds_per_edge = 0.001,
        )
    end

    @testset "cycles, plan validation, mutating edges" begin
        # 1. tune_dag! rejects a cyclic DAG at the cycle guard.
        cyclic = ChoiceDAG(:a)
        add_edge!(cyclic, :ab, :a, :b, identity)
        add_edge!(cyclic, :ba, :b, :a, identity)
        @test !is_acyclic(cyclic)
        cyc_err = try
            tune_dag!(cyclic, :a, [1])
            nothing
        catch e
            e
        end
        @test cyc_err isa ArgumentError
        @test occursin("cycle", sprint(showerror, cyc_err))

        # 2. load_plan validates that saved edges chain from start to target.
        good = ChoiceDAG(:x)
        add_edge!(good, :ab, :x, :y, identity)
        add_edge!(good, :bc, :y, :z, identity)
        plan_path = joinpath(mktempdir(), "plan.toml")
        tune_dag!(good, :z, [1]; plan_path, test_input = [1], seconds_per_edge = 0.001)
        @test load_plan(good, plan_path)([1]) == [1]  # plan itself is valid

        broken_chain = ChoiceDAG(:x)
        add_edge!(broken_chain, :ab, :x, :y, identity)
        add_edge!(broken_chain, :bc, :q, :z, identity)  # :bc.src != :y
        chain_err = try
            load_plan(broken_chain, plan_path)
            nothing
        catch e
            e
        end
        @test chain_err isa ArgumentError
        @test occursin("previous edge", sprint(showerror, chain_err))

        broken_target = ChoiceDAG(:x)
        add_edge!(broken_target, :ab, :x, :y, identity)
        add_edge!(broken_target, :bc, :y, :w, identity)  # ends at :w, plan target is :z
        target_err = try
            load_plan(broken_target, plan_path)
            nothing
        catch e
            e
        end
        @test target_err isa ArgumentError
        @test occursin("declares target", sprint(showerror, target_err))

        # 3. measure_edge(mutates=true) runs on a deepcopy, leaving caller input intact.
        calls = Ref(0)
        x = [1, 2, 3]
        snapshot = copy(x)
        m = measure_edge(
            v -> (calls[] += 1; v[1] = 99; v),
            x;
            mutates = true,
            seconds = 0.01,
        )
        @test calls[] > 0
        @test x == snapshot
        @test m.time >= 0
    end

    @testset "compiled plan honours mutates" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :s, :x, :y, sort!; mutates = true)
        plan = compile_plan(dag, [:s])
        v = [3, 1, 2]
        @test plan(v) == [1, 2, 3]
        @test v == [3, 1, 2]

        dag2 = ChoiceDAG(:x)
        add_edge!(dag2, :id, :x, :mid, identity)
        add_edge!(dag2, :s, :mid, :y, sort!; mutates = true)
        plan2 = compile_plan(dag2, [:id, :s])
        v2 = [3, 1, 2]
        @test plan2(v2) == [1, 2, 3]
        @test v2 == [3, 1, 2]
    end

    @testset "load_plan rejects mismatched start" begin
        d1 = ChoiceDAG(:a)
        add_edge!(d1, :e, :a, :b, x -> x + 1)
        d2 = ChoiceDAG(:c)
        add_edge!(d2, :e, :c, :b, x -> x * 100)
        path = joinpath(mktempdir(), "plan.toml")
        tune_dag!(d1, :b, 1; plan_path = path, seconds_per_edge = 0.001)
        @test_throws ArgumentError load_plan(d2, path)
    end

    @testset "compile_plan and load_plan reject malformed input" begin
        d = ChoiceDAG(:a)
        add_edge!(d, :ab, :a, :b, identity)
        add_edge!(d, :bc, :b, :c, identity)

        # A reversed id list is not a chain: :ab's src does not follow :bc's dst.
        rev_err = try
            compile_plan(d, [:bc, :ab])
            nothing
        catch e
            e
        end
        @test rev_err isa ArgumentError
        @test occursin("ab", sprint(showerror, rev_err))
        @test occursin("previous edge", sprint(showerror, rev_err))

        # Unknown ids must not leak a KeyError.
        @test_throws ArgumentError compile_plan(d, [:nope])

        # Valid chains still compile and run; the first edge's src is not checked.
        @test compile_plan(d, [:ab, :bc])(1) == 1

        path = joinpath(mktempdir(), "plan.toml")
        write(path, "start = \"a\"\ntarget = \"c\"\nedges = [\"ab\", \"bc\"]\n")
        @test load_plan(d, path)(1) == 1

        # Malformed TOML fields must raise ArgumentError, not KeyError/MethodError.
        write(path, "start = \"x\"\n")
        err = try
            load_plan(d, path)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test occursin("edges", sprint(showerror, err))

        write(path, "start = \"a\"\ntarget = \"c\"\nedges = 5\n")
        err = try
            load_plan(d, path)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test occursin("edges", sprint(showerror, err))
    end

    @testset "renamed example_aoc layout stays hermetic" begin
        # The leftover plans are gitignored, so behaviour alone cannot fail before the fix.
        src = read(joinpath(@__DIR__, "runtests.jl"), String)
        @test !occursin("isdir(joinpath(root, \"examples\", \"example1\"))", src)
    end

    @testset "renamed example_aoc layout" begin
        root = dirname(@__DIR__)
        for rel in (
            "examples/example_aoc/example_aoc.jl",
            "examples/example_aoc/README.jl",
            "examples/example_aoc/AGENTS.jl",
            "examples/example_aoc/data.jl",
            "examples/example_aoc/data/data.txt",
            "examples/example_aoc/data/data_test.txt",
            "examples/example_aoc/plans/.gitkeep",
        )
            @test isfile(joinpath(root, rel))
        end
        for rel in (
            "Makefile",
            "README.md",
            "examples/README.md",
            "docs/src/example_aoc.md",
            "AGENTS.md",
        )
            @test !occursin("examples/example1", read(joinpath(root, rel), String))
        end
    end

    @testset "Pareto frontier growth is bounded" begin
        # 12 layers of two alternatives: one fast/high-bytes, one slow/low-bytes.
        # Uncapped, the frontier can double every layer (2^12) and prune is O(n^2).
        sink = Ref{Any}()
        acc = Ref(0)
        fast_edge(x) = (sink[] = Vector{Int}(undef, 1000); x)  # fast, allocates
        # Serial-dependency LCG: genuinely slow, few bytes, not strength-reduced by LLVM.
        slow_edge(x) = begin
            s = 0
            @inbounds for k = 1:100_000
                s = (s * 48271 + 1) % typemax(Int32)
            end
            acc[] = s
            x
        end
        n = 12
        dag = ChoiceDAG(:n0)
        for i = 0:(n-1)
            add_edge!(dag, Symbol("fast", i), Symbol("n", i), Symbol("n", i+1), fast_edge)
            add_edge!(dag, Symbol("slow", i), Symbol("n", i), Symbol("n", i+1), slow_edge)
        end
        elapsed = @elapsed result = @test_warn "capped" tune_dag!(
            dag,
            Symbol("n", n),
            0;
            max_pareto = 4,
            seconds_per_edge = 0.001,
        )
        @test elapsed < 60
        @test length(result.pareto) <= 4

        # Capping must not drop the memory-optimal path (:memory selects by bytes).
        capped = @test_warn "capped" tune_dag!(
            dag,
            Symbol("n", n),
            0;
            max_pareto = 2,
            seconds_per_edge = 0.001,
        )
        uncapped_elapsed = @elapsed uncapped = tune_dag!(
            dag,
            Symbol("n", n),
            0;
            max_pareto = typemax(Int),
            seconds_per_edge = 0.001,
        )
        @test uncapped_elapsed < 60
        min_bytes = minimum(p -> p.bytes, uncapped.pareto)
        @test any(p -> p.bytes == min_bytes, capped.pareto)
        min_allocs = minimum(p -> p.allocs, uncapped.pareto)
        @test any(p -> p.allocs == min_allocs, capped.pareto)
        @test length(capped.pareto) <= 2

        # Issue #60: the growth benchmark's layers must grow the frontier beyond a
        # small cap. A 6-layer in-memory run keeps this fast (no 20-layer shell-out).
        include(joinpath(@__DIR__, "..", "benchmark", "pareto_growth.jl"))
        small, small_target = growth_dag(6)
        grown = tune_dag!(
            small,
            small_target,
            0;
            max_pareto = typemax(Int),
            seconds_per_edge = 0.001,
        )
        @test length(grown.pareto) == 16  # (3 even + 1) * (3 odd + 1), not 7
        capped_growth = @test_warn "capped" tune_dag!(
            small,
            small_target,
            0;
            max_pareto = 4,
            seconds_per_edge = 0.001,
        )
        @test length(capped_growth.pareto) <= 4
    end

    @testset "cap keeps byte and allocation extremes" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :fast, :x, :y, _FixedEdge(1e-6, 245_952, 9))
        add_edge!(dag, :mid, :x, :y, _FixedEdge(3e-6, 114_768, 4))
        add_edge!(dag, :slow, :x, :y, _FixedEdge(5e-6, 144, 5))
        uncapped =
            tune_dag!(dag, :y, 0; max_pareto = typemax(Int), seconds_per_edge = 0.001)
        min_bytes = argmin(p -> p.bytes, uncapped.pareto)
        min_allocs = argmin(p -> p.allocs, uncapped.pareto)
        @test length(uncapped.pareto) == 3
        @test min_bytes.path == [:slow]
        @test min_allocs.path == [:mid]
        @test best_plan(uncapped) == [:fast]

        capped = @test_warn "capped" tune_dag!(
            dag,
            :y,
            0;
            max_pareto = 2,
            seconds_per_edge = 0.001,
        )
        @test length(capped.pareto) <= 2
        @test any(p -> p.path == min_bytes.path, capped.pareto)
        @test any(p -> p.path == min_allocs.path, capped.pareto)
        @test best_plan(capped; criterion = :memory) == min_bytes.path

        # A spare slot keeps the fastest option too.
        kept = AlgoDAG._cap_labels(
            [
                ParetoOption([:fast], 1e-6, 245_952, 9),
                ParetoOption([:noisy], 2e-6, 200_000, 10),
                ParetoOption([:mid], 3e-6, 114_768, 4),
                ParetoOption([:slow], 5e-6, 144, 5),
            ],
            3,
        )
        @test Set(p.path[1] for p in kept) == Set([:fast, :mid, :slow])
    end

    @testset "best_plan :memory and default type warning" begin
        dag = ChoiceDAG(:x)
        add_edge!(dag, :alloc, :x, :y, _FixedEdge(1e-6, 245_952, 9))
        add_edge!(dag, :lean, :x, :y, _FixedEdge(5e-6, 144, 5))
        res = tune_dag!(dag, :y, 0; test_input = 0, seconds_per_edge = 0.001)
        @test res.path == [:alloc]
        @test best_plan(res) == res.path
        @test best_plan(res) == [:alloc]
        @test best_plan(res; criterion = :memory) == [:lean]
        @test best_plan(res; criterion = :allocations) == [:lean]
        @test_throws ArgumentError best_plan(res; criterion = :bogus)
        @test all(p -> p.allocs == sum(res.allocations[id] for id in p.path), res.pareto)

        drift = ChoiceDAG(:x)
        add_edge!(drift, :int, :x, :y, identity)
        add_edge!(drift, :float, :x, :y, x -> Float64(x))
        @test_warn "representation drift" tune_dag!(
            drift,
            :y,
            1;
            test_input = 1,
            seconds_per_edge = 0.001,
        )
    end

    @testset "deterministic tie-break for exactly equal measured times" begin
        paths = Vector{Vector{EdgeId}}()
        for _ = 1:8
            dag = ChoiceDAG(:x)
            add_edge!(dag, :b, :x, :y, _TieEdge(0, 0))  # reverse order on purpose
            add_edge!(dag, :a, :x, :y, _TieEdge(0, 0))
            res = tune_dag!(dag, :y, [1, 2, 3]; seconds_per_edge = 0.001)
            push!(paths, res.path)
            @test best_plan(res; criterion = :pareto) == [[:a], [:b]]
        end
        @test all(==([:a]), paths)

        # Bytes beat allocations, which beat EdgeId.
        by_bytes = ChoiceDAG(:x)
        add_edge!(by_bytes, :a, :x, :y, _TieEdge(16, 1))
        add_edge!(by_bytes, :b, :x, :y, _TieEdge(8, 9))
        @test tune_dag!(by_bytes, :y, 0; seconds_per_edge = 0.001).path == [:b]

        by_allocs = ChoiceDAG(:x)
        add_edge!(by_allocs, :a, :x, :y, _TieEdge(8, 9))
        add_edge!(by_allocs, :b, :x, :y, _TieEdge(8, 1))
        @test tune_dag!(by_allocs, :y, 0; seconds_per_edge = 0.001).path == [:b]

        labels = [
            ParetoOption([:c], 1.0, 8, 0),
            ParetoOption([:a], 1.0, 8, 0),
            ParetoOption([:b], 1.0, 8, 0),
        ]
        @test [p.path[1] for p in AlgoDAG._prune(labels, 0.0)] == [:a, :b, :c]
        @test [p.path[1] for p in AlgoDAG._cap_labels(labels, 2)] == [:a, :c]
    end

    @testset "Mermaid DAG view" begin
        sink = Ref{Any}()
        dag = ChoiceDAG(:x)
        add_edge!(dag, :alloc, :x, :mid, v -> (sink[] = Vector{Int}(undef, 1000); v))
        add_edge!(dag, :lean, :x, :mid, identity)
        add_edge!(dag, :last, :mid, :y, identity)
        res =
            tune_dag!(dag, :y, [1, 2, 3]; test_input = [1, 2, 3], seconds_per_edge = 0.001)
        s = to_mermaid(dag, res)
        @test s isa String
        @test occursin("flowchart", s)

        # Issue #60: arbitrary node ids must not break out of a quoted Mermaid label.
        quoted = ChoiceDAG(Symbol("a\"b"))
        add_edge!(quoted, :step, Symbol("a\"b"), Symbol("line\ntwo\\end"), identity)
        qs = to_mermaid(
            quoted,
            tune_dag!(quoted, Symbol("line\ntwo\\end"), 0; seconds_per_edge = 0.001),
        )
        @test occursin("n1[\"a#quot;b\"]", qs)
        @test occursin("n2[\"line<br/>two#92;end\"]", qs)
        @test !occursin("n1[\"a\"b\"]", qs)
        for line in eachline(IOBuffer(qs))
            startswith(line, "    n") || continue
            occursin("[", line) || continue
            @test match(r"""^    n[0-9]+\["[^"]*"\]$""", line) !== nothing
        end

        @test occursin(r"[0-9]+\.[0-9] (ns|μs|ms|s)", s)
        @test occursin(r"[0-9]+\.[0-9] (B|kB|MB|GB|TB|PB) \([0-9]+", s)
        @test occursin("<br/>", s)
        @test count(" == ", s) == length(res.path)  # thick arrows mark the winners
        label = match(r"\"([^\"]*<br/>[^\"]*)\"", s)
        @test label !== nothing
        lines = split(label[1], "<br/>")
        @test length(lines[1]) == length(lines[2])  # centred label lines

        # An edge with no recorded timing renders as a bare, unlabelled arrow.
        delete!(res.timings, :lean)
        bare = to_mermaid(dag, res)
        @test occursin(r"n1\s*(==>|-->) n2", bare)
        @test count("<br/>", bare) == 2
    end

    @testset "generated beginner-vs-optimized report" begin
        sink = Ref{Any}()
        dag = ChoiceDAG(:x)
        add_edge!(dag, :alloc, :x, :mid, v -> (sink[] = Vector{Int}(undef, 1000); v))
        add_edge!(dag, :lean, :x, :mid, identity)
        add_edge!(dag, :last, :mid, :y, identity)
        res =
            tune_dag!(dag, :y, [1, 2, 3]; test_input = [1, 2, 3], seconds_per_edge = 0.001)
        report = report_markdown(res, (time = 1e-3, allocs = 10, bytes = 100); dag)
        @test report isa String
        @test occursin("beginner", report)
        @test occursin("tuned", report)
        for id in res.path
            @test occursin(String(id), report)
        end
        @test occursin("flowchart", report)
    end

    @testset "opt-in edge diagnostics digest" begin
        include(joinpath(@__DIR__, "..", "scripts", "digest.jl"))
        hotspots = [
            Hotspot(41.2, 82.0, "Vector{SubString}", "@1:18", "_split", "-", "[DYN]"),
            Hotspot(26.8, 11.4, "Dict{Int,Int}", "@1:22", "ht_keyindex2!", "-", ""),
            Hotspot(18.5, 0.0, "-", "@1:25", "parse", "-", "[GC]"),
            Hotspot(9.4, 4.2, "Matrix{Float64}", "@2:898", "materialize", "-", "[PROMO]"),
        ]
        digest = format_digest(
            :parse_v1,
            :lines,
            :pairs,
            380e-6,
            2400,
            148 * 1024,
            62.0,
            410,
            1.0,
            ["day05.jl", "broadcast.jl"],
            hotspots,
        )
        @test occursin("@edge :parse_v1 (lines->pairs) path=62% time=380.0μs", digest)
        @test occursin("allocs=2.4k bytes=148.0KiB [N=410 rate=1.0]", digest)
        @test occursin("@1=day05.jl @2=broadcast.jl", digest)
        @test occursin("L 41%t 82%b @1:18", digest)
        @test occursin("H t%", digest)
        @test occursin("Vector{SubString} [DYN]", digest)
        @test occursin("Matrix{Float64} [PROMO]", digest)
        @test occursin("- [GC]", digest)
        # Sub-millisecond edges are batched inside the barrier loop.
        @test _profile_reps(1e-6) == 100_000
        @test _profile_reps(1.0) == 1
        # A dynamic-dispatch tag belongs to the hotspot's own frame, not the whole edge.
        @test _unstable_at("%3 = x::Any\n%4 = y::Int", "x")
        @test !_unstable_at("%3 = x::Any\n%4 = y::Int", "y")
        # Profiler-internal sample buffers are not edge allocations.
        struct _FakeProfType end
        Base.show(io::IO, ::Type{_FakeProfType}) = print(io, "Profile.Allocs.BufferType")
        @test _is_profiler_alloc((type = _FakeProfType,))
        @test !_is_profiler_alloc((type = Int,))
        # Diagnostics add no runtime dependency.
        project = TOML.parsefile(joinpath(@__DIR__, "..", "Project.toml"))
        @test !haskey(get(project, "deps", Dict()), "Profile")
        @test !haskey(get(project, "deps", Dict()), "InteractiveUtils")
        @test !haskey(get(project, "deps", Dict()), "JET")
    end

    @testset "for_ai_agents API list and plan_path convention" begin
        doc = read(joinpath(@__DIR__, "..", "docs", "src", "for_ai_agents.md"), String)
        api = match(r"## API at a glance\n+```text\n(.*?)```"s, doc)
        @test api !== nothing
        block = api === nothing ? "" : api[1]
        for name in names(AlgoDAG)
            name === :AlgoDAG && continue  # module name, not an export
            @test occursin(String(name), block)
        end
        @test !occursin("plan_path = \"plans/", doc)

        # Bare-name coverage is too weak: a keyword can disappear from the
        # recipe while every exported name still appears. Pin the tune_dag!
        # snapshot to its keywords in src/tune.jl (issue #94).
        tune_entry = match(r"^[ \t]*tune_dag!\(.*?(?=^\S|\z)"ms, block)
        @test tune_entry !== nothing
        @test tune_entry !== nothing && occursin("time_tol=0.01", tune_entry.match)

        # semantic_equal needs its own entry with the documented signature,
        # not just the `equivalent=semantic_equal` mention in tune_dag!.
        @test occursin(r"^semantic_equal\(a, b; rtol=1e-8, atol=1e-10\)"m, block)
    end

    @testset "issue #61 documentation accuracy" begin
        # An explicit module docstring, not the README fallback that Docs.doc supplies
        # for undocumented modules.
        @test any(
            k -> k isa Base.Docs.Binding && k.var === :AlgoDAG,
            keys(Base.Docs.meta(AlgoDAG)),
        )
        module_doc = sprint(show, MIME("text/plain"), Base.Docs.doc(AlgoDAG))
        @test occursin("tune_dag!", module_doc)
        @test occursin("examples/", module_doc)

        # The docs environment pins the versions its pages are built against.
        doc_project = TOML.parsefile(joinpath(@__DIR__, "..", "docs", "Project.toml"))
        compat = get(doc_project, "compat", Dict{String,Any}())
        @test get(compat, "Documenter", "") == "1.20"
        @test get(compat, "DocumenterVitepress", "") == "0.3"

        # The install section states the minimum Julia version.
        readme = read(joinpath(@__DIR__, "..", "README.md"), String)
        @test occursin("Requires Julia 1.10 or newer", readme)

        # No published docs page points at the unpublished roadmap.
        for page in readdir(joinpath(@__DIR__, "..", "docs", "src"); join = true)
            endswith(page, ".md") || continue
            @test !occursin("ROADMAP.md", read(page, String))
        end
    end

    @testset "issue #63 JET compat is bounded" begin
        project = TOML.parsefile(joinpath(@__DIR__, "..", "Project.toml"))
        jet_compat = project["compat"]["JET"]
        # Only these three spellings are implemented below. Reject anything
        # else — notably Pkg's comma union — instead of guessing its meaning:
        # a wrong guess is exactly the regression #63 exists to prevent.
        supported =
            occursin(r"^\s*[\d.]+\s*-\s*[\d.]+\s*$", jet_compat) ||
            occursin(r"^\s*>=\s*[\d.]+\s*$", jet_compat) ||
            occursin(r"^\s*[\d.]+\s*$", jet_compat)
        @test supported || "unsupported compat syntax for the JET guard: extend _admits"

        # Pkg is not in the test sandbox, so the compat range must be evaluated
        # by hand: a bare "a" means >=a, <next segment; "a - b" means >=a,
        # <b with its last segment bumped; ">=a" has no upper bound.
        function _upper(s::AbstractString)::VersionNumber
            parts = split(strip(s), ".")
            numbers = parse.(Int, parts)
            numbers[end] += 1
            return VersionNumber(join(numbers, "."))
        end
        function _admits(compat::AbstractString, version::VersionNumber)::Bool
            s = strip(compat)
            if occursin(" - ", s)
                lo, hi = strip.(split(s, " - "; limit = 2))
                return VersionNumber(lo) <= version < _upper(hi)
            elseif startswith(s, ">=")
                return VersionNumber(strip(s[3:end])) <= version
            end
            return VersionNumber(s) <= version < _upper(s)
        end

        # Pin the evaluator itself: it must judge semantics, not just syntax.
        for (compat, v0137, v10) in [
            ("0.9 - 0", true, false),
            ("0.13", true, false),
            ("0.9 - 0.14", true, false),
            ("0.9 - 0.12", false, false),
            ("0.9", false, false),
            (">=0.9", true, true),
            ("1", false, true),
        ]
            @test _admits(compat, v"0.13.7") == v0137
            @test _admits(compat, v"1.0.0") == v10
        end

        if supported
            @test _admits(jet_compat, v"0.13.7")
            @test !_admits(jet_compat, v"1.0.0")
        end
    end

    @testset "issue #77: the formatter gate is wired into make check" begin
        root = joinpath(@__DIR__, "..")
        makefile = read(joinpath(root, "Makefile"), String)

        # CI's `fast` job fails on formatting; the local gate must catch the same thing.
        check_line = match(r"^check:\s*(.*)$"m, makefile)
        @test check_line !== nothing
        @test "fmt-check" in split(check_line === nothing ? "" : check_line[1])
        @test occursin("fmt-check:", makefile)

        # The gate checks exactly the tracked Julia files CI sees, read-only, and its
        # failure output must name files and give the fix command.
        gate = joinpath(root, "scripts", "check_format.jl")
        @test isfile(gate)
        gate_src = isfile(gate) ? read(gate, String) : ""
        @test occursin("JuliaFormatter", gate_src)
        @test occursin("Cmd([\"git\", \"ls-files\", \"-z\"])", gate_src)
        @test !occursin("\"*.jl\"", gate_src)  # no hand-written extension list
        @test occursin("is_formattable_file", gate_src)
        @test occursin("isfile(path) || continue", gate_src)  # unstaged deletion
        @test occursin("format(files; overwrite = FIX, ignore = String[])", gate_src)
        @test occursin("src/AlgoDAG.jl", gate_src)
        @test occursin("Base.pkgversion(JuliaFormatter)", gate_src)
        @test occursin("make fmt", gate_src)
        @test occursin("not formatted", gate_src)

        # The formatter must live in a gitignored scratch env, not the package deps.
        @test occursin("tmp/fmt-env", makefile)
        ignored = read(joinpath(root, ".gitignore"), String)
        @test occursin("/tmp/", ignored)
        project = TOML.parsefile(joinpath(root, "Project.toml"))
        @test !("JuliaFormatter" in keys(get(project, "deps", Dict())))

        # Scope comes from git, never from glob patterns (which are not root-anchored).
        fmt_config = TOML.parsefile(joinpath(root, ".JuliaFormatter.toml"))
        @test !haskey(fmt_config, "ignore")

        # The scratch env pins JuliaFormatter 2.x itself and refreshes at most once
        # per day, printing the version; CI now reaches it through `make fmt-check`.
        @test occursin("Pkg.add(\"JuliaFormatter\")", makefile)
        @test occursin("Pkg.update(\"JuliaFormatter\")", makefile)
        @test occursin("JuliaFormatter = \"2\"", makefile)
        @test occursin(".refresh-stamp", makefile)
        @test occursin("date +%F", makefile)
        # The package env no longer carries the formatter at all.
        @test !haskey(get(project, "compat", Dict()), "JuliaFormatter")
    end

    @testset "issue #63: CI calls the fmt gate and no test extra provides JuliaFormatter" begin
        root = joinpath(@__DIR__, "..")

        # CI's fast job delegates formatting to the gate that `make check` runs;
        # it no longer resolves the formatter through the project environment.
        ci = read(joinpath(root, ".github", "workflows", "CI.yml"), String)
        fast = first(split(ci, "\n  matrix:"; limit = 2))
        @test occursin("- run: make fmt-check", fast)
        @test !occursin("Pkg.add(\"JuliaFormatter\")", fast)
        @test !occursin("using JuliaFormatter", fast)

        # `JuliaFormatter` must be gone from every project table: a compat entry
        # without deps/weakdeps/extras would make the project itself invalid.
        project = TOML.parsefile(joinpath(root, "Project.toml"))
        @test !haskey(get(project, "compat", Dict()), "JuliaFormatter")
        @test !haskey(get(project, "extras", Dict()), "JuliaFormatter")
        @test !("JuliaFormatter" in get(get(project, "targets", Dict()), "test", String[]))

        # Contributor guidance points at the gate, not at Pkg.add in the package env.
        agents = read(joinpath(root, "AGENTS.md"), String)
        @test !occursin("Test extras: Aqua, JET, JuliaFormatter.", agents)
        @test !occursin("`JuliaFormatter` is a test extra", agents)
        @test occursin("make fmt-check", agents)
    end

    @testset "issue #101: repository guidance matches current sources" begin
        root = dirname(@__DIR__)
        read_text(rel...) = read(joinpath(root, rel...), String)
        agents = read_text("AGENTS.md")
        roadmap = read_text("ROADMAP.md")
        deps = read_text("DEPS_NOTES.md")
        data = read_text("examples", "example_aoc", "data.jl")
        example = read_text("examples", "example_aoc", "example_aoc.jl")

        # AGENTS.md lists only real dependencies and the full source layout.
        @test !occursin("Preferences", agents)
        @test occursin("src/visualize.jl", agents)
        @test occursin("src/report.jl", agents)

        # Each `##` section body, up to the next heading, in ROADMAP.md.
        chunks = split(roadmap, "\n## ")
        section(title) = begin
            i = findfirst(c -> startswith(c, title * "\n"), chunks)
            i === nothing ? "" : chunks[i]
        end
        todo, doing, done = section("TODO"), section("DOING"), section("DONE")

        # Implemented work is recorded as done, not left in TODO, and the
        # example folder / docs paths use their current names.
        @test !occursin("example1", roadmap)
        @test !occursin("docs/src/usecases.md", roadmap)
        for name in ("to_mermaid", "scripts/diagnose.jl", "Graphs.bfs_tree")
            @test !occursin(name, todo)
            @test occursin(name, done)
        end
        @test !occursin("Bake the self-tune winner", doing)
        @test occursin("saves and validates a plan", doing)

        # DEPS_NOTES.md points at the repo, not a removed guide, and names the
        # diagnose script's actual imports (no TOML).
        @test !occursin("user-supplied implementation guide", deps)
        @test !occursin("`Profile`, `InteractiveUtils`, `TOML`", deps)

        # The AoC example's data module carries the example's current name.
        @test occursin("module ExampleAOCData", data)
        @test !occursin("Example1Data", data)
        @test occursin("using .ExampleAOCData", example)
    end

    @testset "issue #98: core module imports are explicit" begin
        src = read(joinpath(@__DIR__, "..", "src", "AlgoDAG.jl"), String)
        lines = strip.(collect(eachline(IOBuffer(src))))

        # src/ only uses Graphs.* and TOML.* qualified names, so the modules
        # themselves belong in scope explicitly, not every exported name.
        @test "import Graphs" in lines
        @test "import TOML" in lines
        @test !("using Graphs" in lines)
        @test !("using TOML" in lines)

        # @b is the only Chairmarks name used in src/, so import just that name.
        @test "using Chairmarks: @b" in lines
        @test !("using Chairmarks" in lines)
    end

    @testset "issue #93: standalone examples qualify AlgoDAG API calls" begin
        root = dirname(@__DIR__)
        scripts = [
            joinpath(root, "examples", "day00", "day00.jl"),
            joinpath(root, "examples", "example_aoc", "example_aoc.jl"),
            joinpath(root, "scripts", "self_tune.jl"),
        ]
        # A startup.jl that loads Graphs/Chairmarks makes bare exports such as
        # add_edge! ambiguous in standalone scripts. Every AlgoDAG call must be
        # module-qualified, as in mixed_precision.jl and self_tuning.jl.
        # The negative lookbehind ignores already-qualified (`AlgoDAG.*`) calls
        # and Graphs.add_edge!; the trailing `(` skips comment mentions.
        call = r"(?<![\w.])(?:add_edge!|ChoiceDAG|load_plan|report_markdown)\("
        for path in scripts
            src = read(path, String)
            @test isempty(collect(eachmatch(call, src)))  # $(basename(path))
        end
    end

    @testset "issue #99: untested edge branches" begin
        @testset "best_plan falls back to res.path without Pareto options" begin
            # TuneResult is immutable, so build one with an empty frontier directly.
            empty_pareto = TuneResult(
                [:a, :b],
                2e-6,
                Dict(:a => 1e-6, :b => 1e-6),
                Dict(:a => 1, :b => 1),
                Dict(:a => 8, :b => 8),
                ParetoOption[],
                :y,
                nothing,
            )
            @test isempty(empty_pareto.pareto)
            @test best_plan(empty_pareto) == [:a, :b]
            @test best_plan(empty_pareto; criterion = :memory) == [:a, :b]
            @test best_plan(empty_pareto; criterion = :allocations) == [:a, :b]
            @test isempty(best_plan(empty_pareto; criterion = :pareto))
        end

        @testset "report_markdown reports n/a for zero or non-finite tuned time" begin
            dag = ChoiceDAG(:x)
            add_edge!(dag, :step, :x, :y, identity)
            beginner = (time = 1e-3, allocs = 10, bytes = 100)
            # estimated_time drives the speedup; timings still render the Mermaid edge.
            for t in (0.0, Inf, NaN)
                res = TuneResult(
                    [:step],
                    t,
                    Dict(:step => 1e-6),
                    Dict(:step => 0),
                    Dict(:step => 0),
                    ParetoOption[],
                    :y,
                    nothing,
                )
                report = report_markdown(res, beginner; dag)
                @test occursin("Speedup: n/a (tuned time is zero or non-finite)", report)
                @test !occursin("x faster", report)
            end
            # Positive control: n/a is specific to the fallback, not a constant.
            res = TuneResult(
                [:step],
                1e-6,
                Dict(:step => 1e-6),
                Dict(:step => 0),
                Dict(:step => 0),
                ParetoOption[],
                :y,
                nothing,
            )
            report = report_markdown(res, beginner; dag)
            @test occursin("Speedup: 1000.0x faster", report)
            @test !occursin("n/a", report)
        end

        @testset "semantic_equal container mismatches and complex tolerance" begin
            @test !semantic_equal([1, 2], [1, 2, 3])
            @test !semantic_equal([1, 2], reshape([1, 2], 1, 2))  # axes differ
            @test !semantic_equal((1, 2), (1, 2, 3))
            @test !semantic_equal((a = 1,), (b = 1,))
            @test !semantic_equal((a = 1, b = 2), (a = 1,))
            @test !semantic_equal(Dict(:a => 1), Dict(:a => 1, :b => 2))
            @test !semantic_equal(Dict(:a => 1), Dict(:b => 1))
            # Equal shapes still compare recursively (guard against vacuous passes).
            @test semantic_equal([1, 2], [1.0, 2.0])
            @test semantic_equal((a = 1,), (a = 1.0,))
            @test semantic_equal(Dict(:a => 1), Dict(:a => 1.0))
            # Complex <: Number, not AbstractFloat: exact ==, no rtol/atol.
            @test semantic_equal(1 + 1im, 1 + 1im)
            @test !semantic_equal(1 + 1im, 1 + 1im + 1e-12im)
        end

        @testset "load_plan rejects wrong-typed fields" begin
            d = ChoiceDAG(:a)
            add_edge!(d, :ab, :a, :b, identity)
            add_edge!(d, :bc, :b, :c, identity)
            function bad_plan_error(fields::String)
                path = joinpath(mktempdir(), "bad.toml")
                write(path, fields)
                err = try
                    load_plan(d, path)
                    nothing
                catch e
                    e
                end
                @test err isa ArgumentError
                return sprint(showerror, err)
            end
            # edges must be a vector of strings, not a vector of integers.
            msg = bad_plan_error("start = \"a\"\ntarget = \"c\"\nedges = [1, 2]\n")
            @test occursin("field edges must contain strings", msg)
            # A mixed vector fails the same way.
            msg = bad_plan_error("start = \"a\"\ntarget = \"c\"\nedges = [\"ab\", 2]\n")
            @test occursin("field edges must contain strings", msg)
            # target and start must be strings, not integers.
            msg = bad_plan_error("start = \"a\"\ntarget = 1\nedges = [\"ab\", \"bc\"]\n")
            @test occursin("field target must be AbstractString", msg)
            msg = bad_plan_error("start = 1\ntarget = \"c\"\nedges = [\"ab\", \"bc\"]\n")
            @test occursin("field start must be AbstractString", msg)
        end

        @testset "mutating compiled plan is type-stable" begin
            dag = ChoiceDAG(:x)
            add_edge!(dag, :s, :x, :y, sort!; mutates = true)
            plan = compile_plan(dag, [:s])
            v = [3, 1, 2]
            @test_opt plan(v)
            @test plan(v) == [1, 2, 3]
            @test v == [3, 1, 2]  # the deepcopy barrier protects the caller
        end
    end

    Aqua.test_all(AlgoDAG)
end
