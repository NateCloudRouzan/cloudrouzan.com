#!/bin/bash
set -euo pipefail

# Run only in the dedicated publisher checkout.
repo=NateCloudRouzan/cloudrouzan.com
branch=automation/everest-workouts
if [ "$#" -ne 1 ]; then
  echo "Usage: bash scripts/publish-everest-workouts.sh PRIVATE_EXPORT" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
if [ "$(git branch --show-current)" != "$branch" ] || [ -n "$(git status --porcelain)" ]; then
  echo "The publisher requires a clean, dedicated $branch checkout." >&2
  exit 1
fi

open_pr=$(gh pr list --repo "$repo" --base main --state open --json number,headRefName,headRefOid --jq 'map(select(.headRefName | startswith("automation/everest-workouts-"))) | (.[0] // empty) | [.number,.headRefOid] | @tsv')
if [ -n "$open_pr" ]; then
  read -r number head <<< "$open_pr"
  if gh pr checks "$number" --repo "$repo"; then
    gh pr merge "$number" --repo "$repo" --squash --match-head-commit "$head"
  fi
  exit 0
fi

git fetch origin main
git merge --ff-only origin/main
node scripts/import-everest-workouts.mjs "$1" --write
feed=src/everest/published-workouts.json
if git diff --quiet -- "$feed"; then exit 0; fi

publish_branch="$branch-$(date -u +%Y%m%dT%H%M%SZ)"
git switch -c "$publish_branch"
git add -- "$feed"
git diff --cached --check
git commit -m "Refresh public Everest workout log"
git switch "$branch"
git push origin "$publish_branch"
gh pr create --repo "$repo" --base main --head "$publish_branch" \
  --title "Refresh public Everest workout log" \
  --body "Refresh the approved public workout fields from the private iCloud export."
