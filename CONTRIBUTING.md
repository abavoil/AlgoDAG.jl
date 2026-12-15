# Contributing

This repository uses an agentic, review-first workflow. Agents propose changes; humans review and merge.

## Source of truth

- **GitHub Issues** are the source of truth for the active backlog, tracked with native issue statuses (`Backlog` → `Todo` → `In progress` → `In review` → `Done`); no Projects board or `agent-ready` label is used. `ROADMAP.md` is a prioritization and design record, not the live board.
- **A short checklist in the draft PR description** is the agent's working memory. Keep it in the PR, not in a separate tracked file.

## Issue contract

Pick or open a small issue using the **Agent-ready task** template. It must state one outcome, the files to touch, acceptance criteria a machine can run, and any external dependencies. Issues that need architecture decisions, secrets, payments or new third-party dependencies are human-only.

## Branch and PR lifecycle

1. One issue → one short-lived branch (`agent/issue-N-short-name`) → one **Draft PR** whose body says `Closes #N`.
2. Commit the test or acceptance check first, then the implementation.
3. Run `make check` locally. CI runs cheap checks on every draft push and heavy matrix jobs after the PR is marked ready; the docs site deploys on merge to `main`.
4. An automated reviewer triages the draft first. Fix its findings before asking for human review.
5. Mark the PR ready for review. A human reviews and merges with squash. Agents never approve or merge their own PRs.

Keep diffs small (roughly 200–300 lines). If the reviewer cannot explain the change in plain English, it does not ship.

## Local commands

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. -e 'using Pkg; Pkg.test()'
make fmt
make check
julia --project=docs docs/make.jl
```

## Building the docs

`make docs` (or `julia --project=docs docs/make.jl`) is expected to print a few
non-fatal messages from Documenter and DocumenterVitepress:

- `Documenter could not auto-detect the building environment. Skipping deployment.` —
  a local build has no CI deploy context; deployment runs in CI on merge to `main`.
- `No logo.png ... Skipping logo replacement` / `No favicon.ico ... Skipping favicon replacement` —
  the project intentionally ships no custom branding, so the default unbranded
  navbar and browser tab are used.
- `Did not detect docs/src/.vitepress/... Substituting in the default file` —
  the stock VitePress theme and plugin config are intentional; no local overrides
  are kept.
- `Did not find docs/package.json ... Substituting default for now` — the
  project intentionally keeps no Node manifest; DocumenterVitepress supplies its
  default VitePress dependencies at build time.

None of these messages change the deployed site; a failed build or any *other*
warning is a real regression.

## Boundaries

Do not edit `.github/workflows/`, security configuration, or dependency manifests without explicit human approval. Never commit secrets. `main` is protected: no direct pushes.

## Releases

Cut a release only after all gates pass on `main`. `make release VERSION=x.y.z` re-runs self-tuning, tags the version and publishes the GitHub release.
