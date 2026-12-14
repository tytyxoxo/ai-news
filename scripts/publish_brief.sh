#!/usr/bin/env bash
# Usage: publish_brief.sh FILE SHA BRANCH
# Copy a brief the routine pushed to its claude/* branch onto main, then delete the branch
# if it touched nothing but articles/. Sets skip=true when the brief is already on main.
set -euo pipefail
FILE=$1 SHA=$2 BRANCH=$3

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git checkout -q -B main origin/main

if [ -e "$FILE" ]; then
  echo "$FILE already on main — not sending again"
  echo "skip=true" >> "${GITHUB_OUTPUT:-/dev/null}"
else
  git checkout "$SHA" -- "$FILE"
  git commit -q -m "Add daily AI brief for $(basename "$FILE" -brief.md)"
  # ponytail: one rebase retry covers the daily prune commit racing us; add a loop if more writers appear
  git push -q origin main || { git pull -q --rebase origin main && git push -q origin main; }
fi

if [ -z "$(git diff --name-only "origin/main...$SHA" -- . ':!articles')" ]; then
  git push -q origin --delete "$BRANCH"
else
  echo "$BRANCH has changes outside articles/ — left for review"
fi
