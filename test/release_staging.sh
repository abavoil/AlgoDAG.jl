#!/usr/bin/env bash
# Simulate scripts/release.sh in a throwaway repo containing unrelated work.
# julia, git push and gh are stubbed; the release must commit only Project.toml.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RELEASE_SH="$SCRIPT_DIR/../scripts/release.sh"
REAL_GIT="$(command -v git)"

SCRATCH_ROOT="${SCRATCH_ROOT:-$HOME/.config/opencode/tmp}"
mkdir -p "$SCRATCH_ROOT"
WORK="$(mktemp -d "$SCRATCH_ROOT/release-staging.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
REPO="$WORK/repo"
BIN="$WORK/bin"
mkdir -p "$REPO/scripts" "$BIN"

cat > "$BIN/julia" <<'EOF'
#!/usr/bin/env bash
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

cp "$RELEASE_SH" "$REPO/scripts/release.sh"
cat > "$REPO/Project.toml" <<'EOF'
name = "Throwaway"
uuid = "11111111-2222-3333-4444-555555555555"
version = "0.1.0"
EOF
echo baseline > "$REPO/tracked.txt"
git -C "$REPO" init -q
git -C "$REPO" config user.email [EMAIL]
git -C "$REPO" config user.name Test
git -C "$REPO" add Project.toml scripts/release.sh tracked.txt
git -C "$REPO" commit -qm baseline

# Unrelated work in two states: untracked, and staged in the index.
echo untracked > "$REPO/untracked.txt"
echo "staged change" > "$REPO/tracked.txt"
git -C "$REPO" add tracked.txt

PATH="$BIN:$PATH" bash "$REPO/scripts/release.sh" 9.9.9 > "$WORK/release.log" 2>&1 || {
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
