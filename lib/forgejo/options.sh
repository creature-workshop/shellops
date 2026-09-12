#!/bin/sh

:<<'DOC'
How Forgejo reads a review's options: the owner, repo and number a call may leave to the manifest and the environment.
DOC

__forgejo_api__normalize_review_options() {
  __forgejo_api__normalize_review_options__pr_num="$(@get "$1" '.review_number' '')"
  __forgejo_api__normalize_review_options__issue_num="$(@get "$1" '.issue_number' '')"

  __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__pr_num"
  ! @defined "$__forgejo_api__normalize_review_options__chosen" && __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__issue_num"

  __forgejo_api__normalize_review_options__owner="$(@get "$1" '.owner' '')"
  __forgejo_api__normalize_review_options__repo="$(@get "$1" '.repo' '')"
  ! @defined "$__forgejo_api__normalize_review_options__owner" && __forgejo_api__normalize_review_options__owner="$(manifest_get org 2>/dev/null || echo '')"
  ! @defined "$__forgejo_api__normalize_review_options__repo" && __forgejo_api__normalize_review_options__repo="$(manifest_get repo 2>/dev/null || echo '')"

  @set "$1" \
    '.review_number'    "$__forgejo_api__normalize_review_options__chosen" \
    '.issue_number' "$__forgejo_api__normalize_review_options__chosen" \
    '.owner'        "$__forgejo_api__normalize_review_options__owner" \
    '.repo'         "$__forgejo_api__normalize_review_options__repo"
}
