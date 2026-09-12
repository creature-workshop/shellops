#!/bin/sh

:<<'DOC'
How GitLab reads a review's options: the owner, repo and number a call may leave to the manifest and the environment.
DOC

: <<'DOC'
Canonicalize the caller's options so every PR-comment function sees a
consistent set of keys regardless of which subset the caller populated.

.review_number and .issue_number are coalesced to whichever was supplied (PR
first), so downstream code can read either key without caring which the
caller set. Owner/repo are passed through when present but never backfilled
from the manifest — the flat manifest identity would collapse a nested
project path like group/sub/repo to group/repo, shadowing the subgroup-
correct fallback chain in __gitlab_api__project_path.

Usage: __gitlab_api__normalize_review_options "$options"
DOC
__gitlab_api__normalize_review_options() {
  __gitlab_api__normalize_review_options__pr_num="$(@get "$1" '.review_number' '')"
  __gitlab_api__normalize_review_options__issue_num="$(@get "$1" '.issue_number' '')"

  __gitlab_api__normalize_review_options__chosen="$__gitlab_api__normalize_review_options__pr_num"
  ! @defined "$__gitlab_api__normalize_review_options__chosen" && __gitlab_api__normalize_review_options__chosen="$__gitlab_api__normalize_review_options__issue_num"

  __gitlab_api__normalize_review_options__owner="$(@get "$1" '.owner' '')"
  __gitlab_api__normalize_review_options__repo="$(@get "$1" '.repo' '')"

  @set "$1" \
    '.review_number'    "$__gitlab_api__normalize_review_options__chosen" \
    '.issue_number' "$__gitlab_api__normalize_review_options__chosen" \
    '.owner'        "$__gitlab_api__normalize_review_options__owner" \
    '.repo'         "$__gitlab_api__normalize_review_options__repo"
}
