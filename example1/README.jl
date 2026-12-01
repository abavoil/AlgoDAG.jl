# Document file: run `julia --project example1/README.jl` to print this text.
println(raw"""
example1 — a worked DAG of alternative implementations
======================================================

This folder documents a small, complete AlgoDAG.jl example. It mirrors the
workflow in examples/day00.jl but uses a sorting-and-counting problem so the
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
are named by (value, representation), so :vecs and :sorted_vecs are distinct
nodes. A sorted node unlocks cheaper downstream steps.

Candidate steps:
  * :lines        -> :vecs        : parse the input (hand-written parser)
  * :vecs         -> :sorted_vecs : hand-written quicksort, merge sort,
                                   insertion sort
  * :sorted_vecs  -> :count       : sorted two-pointer, prefix sums
  * :vecs         -> :count       : naive O(n^2) counting, dict counting

Notes on the candidates:
  * quicksort and merge sort are the fast general-purpose sorts.
  * insertion sort is included to show the tuner rejecting a slow option.
  * naive O(n^2) counting and dict counting work on unsorted :vecs.
  * sorted two-pointer and prefix sums only apply to :sorted_vecs — this is
    the payoff for keeping the two representations as separate nodes.

3. Build and tune
-----------------
Run the example script with --tune, then again without it, e.g.:

  julia --project <example1 script>.jl --tune
  julia --project <example1 script>.jl

The --tune run verifies every alternative agrees with the naive iteration on
the sample input, times every edge with Chairmarks, and writes the fastest
path to a TOML plan. Without --tune, the script loads the saved plan with
load_plan and executes it.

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
