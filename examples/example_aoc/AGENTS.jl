# Document file: run `julia --project examples/example_aoc/AGENTS.jl` to print this text.
println(raw"""
AGENTS.jl — workflow rules for example_aoc/
==========================================

These rules apply when editing or extending anything in this folder.

1. Run the tests
   julia --project -e 'using Pkg; Pkg.test()'
   Do not claim a change works until the suite passes. For performance claims,
   also run Aqua.test_all(AlgoDAG) and JET.@test_opt on a loaded CompiledPlan
   call.

2. Never relax tolerances silently
   Keep expected_test values and correctness checks exactly as they are. If a
   check fails, fix the implementation. Do not loosen expected answers, skip
   verification, or disable assertions just to make things pass.

3. Name nodes by (value, representation)
   For example, :vecs (unsorted) and :sorted_vecs (sorted) are separate nodes.
   Never collapse distinct representations into one node — that breaks DP
   optimal substructure and prevents zero-allocation downstream edges.

4. Keep the naive iteration for comparison
   The deliberately naive first solution stays in the folder as the baseline.
   Do not delete it or fold it into the DAG; it is the "before" picture used
   to confirm the tuned plan is both correct and faster.

5. Report the measured optimal path
   To answer "which implementation is fastest", run the example — every run
   tunes — and report the chosen EdgeIds from the TuneResult path and the
   bottleneck table. Do not guess from intuition — quote measured times and
   the saved TOML plan.

Benchmarking reminders:
   * Time edges through the measure_edge(fn::F, x::X) where {F,X} barrier.
   * Set mutates=true for in-place functions; they are deep-copied per eval.
   * Avoid mutates=true on sub-30 microsecond steps when a pure version exists.
   * Chairmarks, not BenchmarkTools: @b returns .time/.allocs/.bytes/.evals.
""")
