#!/bin/bash
set -euo pipefail

repo=NateCloudRouzan/cloudrouzan.com
branch=automation/outwork-workouts
feed=src/outwork-nate/workouts.json
if [ "$#" -ne 1 ]; then
  echo "Usage: bash scripts/publish-outwork-workouts.sh PRIVATE_EXPORT" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
if [ "$(git branch --show-current)" != "$branch" ] || [ -n "$(git status --porcelain)" ]; then
  echo "The publisher needs a clean, dedicated $branch checkout." >&2
  exit 1
fi

# A scheduled retry only advances the outstanding publication.
pending=$(gh pr list --repo "$repo" --base main --state open --json number,headRefName,headRefOid \
  --jq 'map(select(.headRefName | startswith("automation/outwork-workouts-"))) | (.[0] // empty) | [.number,.headRefOid] | @tsv')
if [ -n "$pending" ]; then
  read -r number head <<< "$pending"
  status=$(gh api "repos/$repo/commits/$head/check-runs" \
    --jq '[.check_runs[] | select(.name=="Workers Builds: cloudrouzan") | .conclusion // .status] | first // "waiting"')
  case "$status" in
    success) gh pr merge "$number" --repo "$repo" --squash --match-head-commit "$head" ;;
    failure|cancelled|timed_out) echo "Cloudflare preview $status for PR #$number." >&2; exit 1 ;;
    *) echo "Waiting for the Cloudflare preview on PR #$number."; exit 0 ;;
  esac
  TZ=America/Los_Angeles date +%F > "$(git rev-parse --git-path outwork-last-publish)"
  exit 0
fi

today=$(TZ=America/Los_Angeles date +%F)
hour=$(TZ=America/Los_Angeles date +%H)
stamp=$(git rev-parse --git-path outwork-last-publish)
if [ "$hour" -lt 7 ] || { [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$today" ]; }; then
  exit 0
fi

git fetch origin main
git merge --ff-only origin/main
# Leave even a failed import or commit ready for the next scheduled retry.
cleanup() {
  git restore --staged --worktree -- "$feed"
  if [ "$(git branch --show-current)" != "$branch" ]; then git switch "$branch"; fi
}
trap cleanup EXIT
# iCloud Drive may evict the export whenever the iPhone replaces it.
# Request its contents before Node reads the placeholder, and retry on the
# next scheduled run if iCloud cannot finish the download in time.
if [[ "$(stat -f '%Sf' "$1")" == *dataless* ]]; then
  /usr/bin/brctl download "$1"
  for attempt in {1..30}; do
    if [[ "$(stat -f '%Sf' "$1")" != *dataless* ]]; then
      break
    fi
    sleep 1
  done
  if [[ "$(stat -f '%Sf' "$1")" == *dataless* ]]; then
    echo "Waiting for iCloud to download the workout export; will retry." >&2
    exit 1
  fi
fi
node scripts/import-outwork-workouts.mjs "$1" --write
git show "HEAD:$feed" | node --input-type=module -e '
  import { readFileSync } from "node:fs";
  const previous = JSON.parse(readFileSync(0, "utf8"));
  const next = JSON.parse(readFileSync(process.argv[1], "utf8"));
  if (Object.keys(previous).some(day => !Object.hasOwn(next, day))) {
    throw new Error("The export omits previously published days.");
  }
' "$feed"

if git diff --quiet -- "$feed"; then
  # iCloud may deliver a newer export later in the morning.
  exit 0
fi

publish_branch="$branch-$(date -u +%Y%m%dT%H%M%SZ)"
git switch -c "$publish_branch"
git add -- "$feed"
git diff --cached --check
git commit -m "Refresh public Diesel workout summaries"
git switch "$branch"
git push origin "$publish_branch"
gh pr create --repo "$repo" --base main --head "$publish_branch" \
  --title "Refresh public Diesel workout summaries" \
  --body "Publish the validated daily workout summaries from the private iCloud export."
