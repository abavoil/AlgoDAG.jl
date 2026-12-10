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

## Boundaries

Do not edit `.github/workflows/`, security configuration, or dependency manifests without explicit human approval. Never commit secrets. `main` is protected: no direct pushes.

## Releases

Cut a release only after all gates pass on `main`. `make release VERSION=x.y.z` re-runs self-tuning, tags the version and publishes the GitHub release.
