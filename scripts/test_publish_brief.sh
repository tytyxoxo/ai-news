#!/usr/bin/env bash
# Self-check for publish_brief.sh against a throwaway bare remote: bash scripts/test_publish_brief.sh
set -euo pipefail
SCRIPT=$(cd "$(dirname "$0")" && pwd)/publish_brief.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
no() { if "$@"; then echo "FAIL: expected false: $*" >&2; exit 1; fi; }
g() { git -C "$1" -c user.name=t -c user.email=t@t "${@:2}"; }

git init -q --bare -b main "$T/remote.git"
git clone -q "$T/remote.git" "$T/seed" 2>/dev/null
mkdir "$T/seed/articles"; echo old > "$T/seed/articles/2026-12-01-brief.md"
g "$T/seed" add -A; g "$T/seed" commit -qm init; g "$T/seed" push -q origin main

# routine: brief on claude/a; meanwhile main gets a prune commit (race)
g "$T/seed" checkout -qb claude/a; echo news > "$T/seed/articles/2026-12-14-brief.md"
g "$T/seed" add -A; g "$T/seed" commit -qm brief; g "$T/seed" push -q origin claude/a
SHA=$(g "$T/seed" rev-parse HEAD)
g "$T/seed" checkout -q main; g "$T/seed" rm -q articles/2026-12-01-brief.md; g "$T/seed" commit -qm prune; g "$T/seed" push -q origin main

# 1) publishes to main, deletes branch, no skip
git clone -q "$T/remote.git" "$T/ci"
(cd "$T/ci" && GITHUB_OUTPUT="$T/out1" "$SCRIPT" articles/2026-12-14-brief.md "$SHA" claude/a)
[ "$(git -C "$T/remote.git" show main:articles/2026-12-14-brief.md)" = news ]
no git -C "$T/remote.git" cat-file -e main:articles/2026-12-01-brief.md 2>/dev/null   # prune kept
no git -C "$T/remote.git" rev-parse -q --verify refs/heads/claude/a >/dev/null
no grep -q skip "$T/out1" 2>/dev/null

# 2) re-push of same brief: skip=true, main untouched
g "$T/seed" push -q origin "$SHA:refs/heads/claude/a"
BEFORE=$(git -C "$T/remote.git" rev-parse main)
git clone -q "$T/remote.git" "$T/ci2"
(cd "$T/ci2" && GITHUB_OUTPUT="$T/out2" "$SCRIPT" articles/2026-12-14-brief.md "$SHA" claude/a)
grep -q 'skip=true' "$T/out2"
[ "$(git -C "$T/remote.git" rev-parse main)" = "$BEFORE" ]

# 3) branch touching non-article files is kept
g "$T/seed" checkout -qb claude/b "$SHA"; echo x > "$T/seed/other.txt"; echo n2 > "$T/seed/articles/2026-12-15-brief.md"
g "$T/seed" add -A; g "$T/seed" commit -qm mixed; g "$T/seed" push -q origin claude/b
git clone -q "$T/remote.git" "$T/ci3"
(cd "$T/ci3" && "$SCRIPT" articles/2026-12-15-brief.md "$(g "$T/seed" rev-parse HEAD)" claude/b) >/dev/null
git -C "$T/remote.git" rev-parse -q --verify refs/heads/claude/b >/dev/null
no git -C "$T/remote.git" cat-file -e main:other.txt 2>/dev/null

echo "OK publish_brief"
