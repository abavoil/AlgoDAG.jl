---
name: algodag-maintenance
description: AlgoDAG maintenance — run read-only maintenance, quality, or performance sweeps and pre-release audits for the AlgoDAG.jl package. Use when asked for a full maintenance check, a single audit category (API, docs, compile, inference, benchmarks, deps, tests, architecture), or a release-readiness review.
---

# AlgoDAG maintenance

Thin AlgoDAG.jl wrapper over the generic Julia maintenance skills. Run everything read-only by default: report high/medium/low findings with file/line or command evidence plus skipped checks and their reason. Apply fixes only when explicitly asked, and then finish with `make check`. Leave scheduled tasks and CI wiring unchanged unless a human asks for that work.

If the generic skill files are unavailable because the global skills repo is not cloned, run the same category read-only using the AlgoDAG paths, facts, and gates below.

## Route the request

| Request | Load and follow |
| --- | --- |
| Full maintenance sweep | `julia-maintenance` (umbrella; calls the audits below) |
| API surface | `julia-api-audit` |
| Docs and docstrings | `julia-docs-audit` |
| Precompile / dispatch / allocations | `julia-compile-audit` |
| Type stability | `julia-inference-audit` |
| Benchmark harness | `julia-benchmark-audit` |
| Dependencies and compat | `julia-deps-audit` |
| Test suite quality | `julia-test-audit` |
| Release readiness | `julia-release-check` |
| Layout and coupling | `julia-architecture-audit` |

`julia-performance` is the separate optimization skill; the automatic sweep uses the audit skills above.

## AlgoDAG commands

Always pass `--project`.

| Command | Purpose |
| --- | --- |
| `julia --project=. -e 'using Pkg; Pkg.instantiate()'` | Resolve root environment (`Manifest.toml` is gitignored) |
| `make test` or `julia --project=. -e 'using Pkg; Pkg.test()'` | Test suite with Aqua and JET extras |
| `make docs` | Instantiate `docs/` and render to `docs/build/1` |
| `make check` | Full gate: `test docs examples self-tune fmt-check` |
| `make fmt-check` / `make fmt` | Tracked-file formatter check / fix via gitignored `tmp/fmt-env` |
| `make release VERSION=x.y.z` | `make check`, then `scripts/release.sh` |
| `julia --project=. benchmark/pareto_growth.jl` | Chairmarks/fixed-cost frontier growth benchmark (also included in tests) |
| `julia --project=. scripts/diagnose.jl <edge-id>` | Standalone edge profiling/JET CLI, outside package deps |
| `bash test/release_staging.sh` | Stubbed release commit-isolation test |

## Project facts

- Version 0.4.0; Julia compat 1.10; deps Chairmarks, Graphs, TOML (stdlib); test extras Aqua and JET; no weakdeps or extensions.
- Docs use DocumenterVitepress with `checkdocs = :exports`; no doctest or linkcheck is configured. `docs/Project.toml` covers Documenter and DocumenterVitepress.
- CI workflows are CI, Docs, and SemanticPR; no coverage reporting is configured.
- Dependabot covers root GitHub Actions and Julia packages weekly; it does not cover `docs/Project.toml`. There is no CompatHelper workflow.
- Tests include meta-tests asserting exact strings in the Makefile, CI workflows, `AGENTS.md`, `Project.toml`, README, docs, and scripts. Treat prose edits as test-affecting changes.

## Audit overrides

- **API (`julia-api-audit`)**: exports are snapshotted in `docs/src/for_ai_agents.md` (`## API at a glance`) and Aqua runs in tests. ExplicitImports is not a dependency; use a throwaway environment and leave manifests untouched. New dependencies require explicit human approval. Treat `AGENTS.md` and `Project.toml` as the source of truth for dependencies: there is no Preferences dependency (the `ROADMAP.md` entry is idea-only).
- **Docs (`julia-docs-audit`)**: verify with `make docs` and `checkdocs = :exports`; rely on static docs tests in `test/runtests.jl` for pages, anchors, API snapshot, and compat pins. There is no doctest or linkcheck to report against.
- **Compile / inference (`julia-compile-audit`, `julia-inference-audit`)**: JET is a test extra, with `@test_opt plan([1, 2, 3])` in the suite. Keep the function barrier `measure_edge(fn::F, x::X; ...) where {F,X}` and read Chairmarks `.time` (seconds), `.allocs`, and `.bytes`. Use `scripts/diagnose.jl <edge-id>` for one-edge profiling/JET. SnoopCompile and AllocCheck need a throwaway env unless a human approves adding them.
- **Benchmarks (`julia-benchmark-audit`)**: Chairmarks only, always through the function barrier, with `benchmark/pareto_growth.jl` as the checked-in benchmark. AirspeedVelocity expects `benchmark/benchmarks.jl` plus a `SUITE` binding, which are absent; propose that harness only.
- **Dependencies (`julia-deps-audit`)**: manage with Pkg only. Leave `Manifest.toml` files to Pkg resolution. Note the `docs/Project.toml` Dependabot gap and the absence of CompatHelper.
- **Tests (`julia-test-audit`)**: deterministic `_TieEdge` and `_FixedEdge` measurement stubs anchor tie-break tests; meta-tests inspect repository text and scripts; coverage is not configured. `mutates=true` edges require a fresh `deepcopy` per evaluation; keep the flag accurate.
- **Release (`julia-release-check`)**: use the custom `make release VERSION=x.y.z` path; `make check` is a prerequisite. `scripts/release.sh` first preflights that HEAD is on `main` and that tag `v$VERSION` does not already exist, aborting before any verification or version edit; then it verifies and self-tunes, edits `Project.toml`, commits only `Project.toml`, tags, pushes, and publishes. It deliberately does not require a fully clean tree: the release commit uses a `Project.toml` pathspec, so unrelated staged work is excluded and untracked files are never added (verified by `bash test/release_staging.sh`). Release notes derive from `.github/release.yml`; publishing adds a three-bullet TL;DR with benchmark impact. `main` is protected: land work through PRs. `OrgMaintenanceScripts` runs only read-only/dry-run/local or with explicit human approval. Tag, push, and publish only when a human explicitly asks.
- **Architecture (`julia-architecture-audit`)**: report refactor proposals read-only. Treat `AGENTS.md`, `Project.toml`, and `examples/` as the source of truth for current layout and dependencies; `ROADMAP.md` is only a design/prioritization record, not a spec of shipped code (e.g. examples live under `examples/<name>/`, with no `example1` folder). Report drift generically rather than freezing specific stale-text examples. Leave refactors unapplied unless requested.

## Guardrails

- Keep `:pairs` and `:sorted` as separate nodes; collapsing them breaks DP optimal substructure.
- Qualify `AlgoDAG.add_edge!`, `AlgoDAG.best_plan`, `AlgoDAG.load_plan`, and other non-exported/non-main names in scripts; use `tune_dag!` unqualified.
- Format only through `make fmt`/`make fmt-check` and the gitignored `tmp/fmt-env`; `[deps]` stays free of Preferences, JET, Profile, InteractiveUtils, JuliaFormatter, and other dev tools.
- Keep generated `plans/*.toml` ignored and preserve `.gitkeep` files. Day-1 data files under `examples/*/data/` are inputs.
- GitHub Issues and their native statuses are the source of truth; leave `TODO.md`, `plan.md`, `tasks.md`, and changelog files uncreated/uncommitted.
- Changes under `.github/workflows/` and dependency manifests (including `Project.toml` deps/compat) need explicit human approval.

## Completion criterion

Each requested audit has findings tied to a file/line or reproducible command, grouped into high/medium/low priorities, with every skipped check named and its reason stated. If and only if fixes were requested, the working tree contains only the requested changes and `make check` passes (report exact command output and any pre-existing failures).
