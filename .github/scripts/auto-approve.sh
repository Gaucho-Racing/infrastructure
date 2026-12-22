#!/usr/bin/env bash
set -euo pipefail

CONFIG=.github/auto-approve.json

skip() {
  echo "Not auto-approving: $1"
  exit 0
}

service="$(jq -c --arg ref "$HEAD_REF" 'first(.services[] | select(.branch == $ref)) // empty' "$CONFIG")"
[ -n "$service" ] || skip "no entry for $HEAD_REF in $CONFIG"

[ "$PR_AUTHOR" = "$(jq -r '.author' "$CONFIG")" ] || skip "PR author $PR_AUTHOR is not the configured bot"

path="$(jq -r '.kustomization' <<<"$service")"
tag_pattern="$(jq -r '.tag_pattern' <<<"$service")"
images="$(jq -c '.images' <<<"$service")"

case "$path" in
  kubernetes/*/kustomization.yaml) ;;
  *) skip "$path is not a kustomization under kubernetes/" ;;
esac

changed="$(gh api --paginate "repos/$REPO/pulls/$PR_NUMBER/files" --jq '.[].filename')"
[ "$changed" = "$path" ] || skip "PR touches files other than $path"

fetch() {
  gh api -H "Accept: application/vnd.github.raw+json" "repos/$REPO/contents/$path?ref=$1"
}

# Blank the allowed images' tags so any other difference between base and head fails the comparison.
normalize() {
  yq -o=json '.' | jq -S --argjson allowed "$images" \
    '.images |= map(if (.name as $n | $allowed | index($n)) then .newTag = "-" else . end)'
}

base_normalized="$(fetch "$BASE_SHA" | normalize)"
head_normalized="$(fetch "$HEAD_SHA" | normalize)"
[ "$base_normalized" = "$head_normalized" ] || skip "PR changes more than the allowed image tags"

head_tags="$(fetch "$HEAD_SHA" | yq -o=json '.' | jq -r --argjson allowed "$images" \
  '.images[]? | select(.name as $n | $allowed | index($n)) | .newTag')"
[ -n "$head_tags" ] || skip "no allowed images found in $path"

while IFS= read -r tag; do
  [[ "$tag" =~ $tag_pattern ]] || skip "tag '$tag' does not match $tag_pattern"
done <<<"$head_tags"

body="Auto-approved: this PR matches the \`$HEAD_REF\` rule in \`$CONFIG\`.

- Only \`$path\` changed, and only the tags of the allowed images.
- Every new tag matches \`$tag_pattern\`.

Merging once required checks pass. Any new push re-runs these checks."

gh api --method POST "repos/$REPO/pulls/$PR_NUMBER/reviews" \
  -f commit_id="$HEAD_SHA" \
  -f event=APPROVE \
  -f body="$body"

# Atlantis posts its checks after the PR opens, so wait until every requirement is met.
# UNSTABLE counts as ready: it only means non-required checks are not green, and this job's own
# check is one of them. Branch protection still rejects the merge if a required check is missing.
for _ in $(seq 1 "${MERGE_WAIT_ATTEMPTS:-60}"); do
  state="$(gh pr view "$PR_NUMBER" --repo "$REPO" --json mergeStateStatus --jq '.mergeStateStatus')"
  case "$state" in
    CLEAN | UNSTABLE)
      gh pr merge "$PR_NUMBER" --repo "$REPO" --squash --match-head-commit "$HEAD_SHA"
      exit 0
      ;;
    BEHIND | DIRTY)
      echo "::error::PR is $state; it must be rebuilt on the latest main before it can merge."
      exit 1
      ;;
  esac
  echo "Merge state is $state; waiting for required checks."
  sleep "${MERGE_WAIT_SECONDS:-15}"
done

echo "::error::Timed out waiting for required checks; last merge state was $state."
exit 1
