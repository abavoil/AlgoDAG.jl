#!/usr/bin/env bash
# Release gate: verify, self-tune, bump version, tag, push, publish.
set -euo pipefail
VERSION="${1:?usage: bash scripts/release.sh VERSION}"
cd "$(dirname "$0")/.."

julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. scripts/self_tune.jl

# macOS sed syntax; on Linux use `sed -i`.
sed -i '' "s/^version = \".*\"/version = \"$VERSION\"/" Project.toml

git add -A
if ! git diff --cached --quiet; then
  git commit -m "chore: release v$VERSION"
fi
git tag "v$VERSION"
git push origin main --tags
gh release create "v$VERSION" --title "v$VERSION" --generate-notes
