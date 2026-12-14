#!/usr/bin/env bash
# Simulate scripts/release.sh in a throwaway repo containing unrelated work.
# julia, git push and gh are stubbed; the release must commit only Project.toml
# and must reject a non-main branch or an existing tag before doing any work.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RELEASE_SH="$SCRIPT_DIR/../scripts/release.sh"
REAL_GIT="$(command -v git)"

SCRATCH_ROOT="${SCRATCH_ROOT:-$HOME/.config/opencode/tmp}"
mkdir -p "$SCRATCH_ROOT"
WORK="$(mktemp -d "$SCRATCH_ROOT/release-staging.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
BIN="$WORK/bin"
mkdir -p "$BIN"

# Julia stub records invocations so guards can be checked before checks run.
cat > "$BIN/julia" <<EOF
#!/usr/bin/env bash
echo julia >> "$WORK/julia.invocations"
exit 0
EOF
cat > "$BIN/gh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "$BIN/git" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = push ]; then
  echo "[stub] git push intercepted" >&2
  exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$BIN/julia" "$BIN/gh" "$BIN/git"

setup_repo() {
  local repo="$1"
  mkdir -p "$repo/scripts"
  cp "$RELEASE_SH" "$repo/scripts/release.sh"
  cat > "$repo/Project.toml" <<'EOF'
name = "Throwaway"
uuid = "11111111-2222-3333-4444-555555555555"
version = "0.1.0"
EOF
  echo baseline > "$repo/tracked.txt"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email [EMAIL]
  git -C "$repo" config user.name Test
  git -C "$repo" add Project.toml scripts/release.sh tracked.txt
  git -C "$repo" commit -qm baseline
}

run_release() {
  local repo="$1" log="$2"
  rm -f "$WORK/julia.invocations"
  PATH="$BIN:$PATH" bash "$repo/scripts/release.sh" 9.9.9 > "$log" 2>&1
}

# A guard rejection must happen before Julia checks and before any version edit.
assert_rejected() {
  local label="$1" log="$2" repo="$3"
  if [ -f "$WORK/julia.invocations" ]; then
    echo "FAIL: $label ran Julia checks before rejecting" >&2
    exit 1
  fi
  if grep -q 'version = "9.9.9"' "$repo/Project.toml"; then
    echo "FAIL: $label edited Project.toml before rejecting" >&2
    exit 1
  fi
  echo "PASS: $label rejected before checks/edit: $(head -n1 "$log")"
}

# --- Happy path: on main, no existing tag; unrelated work stays out of the commit. ---
REPO="$WORK/repo"
setup_repo "$REPO"
echo untracked > "$REPO/untracked.txt"
echo "staged change" > "$REPO/tracked.txt"
git -C "$REPO" add tracked.txt

run_release "$REPO" "$WORK/release.log" || {
  echo "release.sh failed:" >&2
  cat "$WORK/release.log" >&2
  exit 1
}
files="$(git -C "$REPO" show --pretty=format: --name-only HEAD | sed '/^$/d' | sort)"
echo "release commit files: $(echo "$files" | tr '\n' ' ')"
if [ "$files" != "Project.toml" ]; then
  echo "FAIL: release commit swept in unrelated work" >&2
  exit 1
fi
echo "PASS: release commit contains only Project.toml"

# --- Guard: a non-main current branch is rejected before any work. ---
REPO="$WORK/branch-repo"
setup_repo "$REPO"
git -C "$REPO" checkout -qb feature
if run_release "$REPO" "$WORK/branch.log"; then
  echo "FAIL: release.sh succeeded from a non-main branch" >&2
  cat "$WORK/branch.log" >&2
  exit 1
fi
assert_rejected "non-main branch" "$WORK/branch.log" "$REPO"

# --- Guard: an existing v9.9.9 tag is rejected before any work. ---
REPO="$WORK/tag-repo"
setup_repo "$REPO"
git -C "$REPO" tag v9.9.9
if run_release "$REPO" "$WORK/tag.log"; then
  echo "FAIL: release.sh succeeded with an existing tag" >&2
  cat "$WORK/tag.log" >&2
  exit 1
fi
assert_rejected "existing tag" "$WORK/tag.log" "$REPO"
