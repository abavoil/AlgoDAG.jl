# Document file: run `julia --project examples/example_aoc/README.jl` to print this text.
println(raw"""
example_aoc — a worked DAG of alternative implementations
=========================================================

This folder documents a small, complete AlgoDAG.jl example. It mirrors the
workflow in examples/day00/day00.jl but uses a sorting-and-counting problem so the
candidate algorithms are easy to read.

1. The naive first iteration (kept on purpose)
-----------------------------------------------
Start with a deliberately naive, single-path beginner solution: read the
input, sort it with the language default, and count matches with a double
loop. It is correct but slow, and it has no alternatives. Keep this file as
the baseline you compare the tuned plan against — it is the "before" picture.

2. A DAG of alternative implementations
---------------------------------------
Break the solution into steps and supply several candidates per step. Nodes
are named by (value, representation), so :pairs and :sorted are distinct
nodes. A sorted node unlocks cheaper downstream steps.

Candidate steps:
  * :lines       -> :pairs       : parse_split, parse_manual
  * :pairs       -> :sorted      : sort_builtin, sort_inplace! (mutates=true),
                                   sort_merge, sort_quick, sort_insertion
  * :sorted      -> :part1       : p1_broadcast, p1_loop, p1_zip
  * :sorted      -> :hist_dict   : hist_dict (Dict counts)
  * :hist_dict   -> :part2       : p2_dict
  * :sorted      -> :hist_rle    : hist_rle ((value, count) runs)
  * :hist_rle    -> :part2       : p2_rle (two-pointer over runs)
  * :sorted      -> :part2       : p2_sorted_scan (no histogram object)
  * :pairs       -> :left_counts : counts_right (count only the right column)
  * :left_counts -> :part2       : p2_left_counts (no sort at all)

Notes on the candidates:
  * sort_inplace! sorts the fresh vectors from the parse edges in place; it is
    marked mutates=true and deep-copied for each benchmark eval.
  * insertion sort is included to show the tuner rejecting a slow option.
  * :hist_dict and :hist_rle are distinct representations of the same counts,
    so the DP can choose between dict lookups and run-length scans.
  * p2_sorted_scan and the :left_counts path skip building a histogram; the
    latter also skips sorting. This is the payoff for keeping the
    representations as separate nodes.

3. Build and tune
-----------------
Every run tunes and reports; the script does not read command-line arguments.
It verifies every alternative against the naive iteration on the sample input,
times every edge with Chairmarks, writes the fastest path to a TOML plan, then
loads the saved plan with load_plan and executes it.

  julia --project examples/example_aoc/example_aoc.jl

4. Reading the optimal path
---------------------------
The tune result prints a bottleneck table sorted by percent of total time;
the top rows are where to optimize next. result.path lists the chosen EdgeIds
in order, and result.estimated_time is their summed time. The saved TOML
stores per-edge time, allocations and bytes under [edge_timings],
[edge_allocations] and [edge_bytes], plus a pareto array of options with
total time and total bytes.

Use best_plan(result; criterion=:memory) or criterion=:pareto to re-read the
same measurements with a different objective.
""")
