#!/usr/bin/env bash
# Release gate: verify, self-tune, bump version, tag, push, publish.
set -euo pipefail
VERSION="${1:?usage: bash scripts/release.sh VERSION}"
cd "$(dirname "$0")/.."

julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. scripts/self_tune.jl

# `-i.bak` with an attached suffix is portable across BSD and GNU sed; drop the backup.
sed -i.bak "s/^version = \".*\"/version = \"$VERSION\"/" Project.toml && rm -f Project.toml.bak

git add Project.toml
if ! git diff --cached --quiet; then
  # Pathspec keeps any previously staged unrelated work out of the release commit.
  git commit -m "chore: release v$VERSION" -- Project.toml
fi
git tag "v$VERSION"
git push origin main --tags
gh release create "v$VERSION" --title "v$VERSION" --generate-notes
