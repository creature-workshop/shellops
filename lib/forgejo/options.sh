#!/bin/sh

:<<'FRAGMENT'
How Forgejo reads a review's options: the owner, repo and number a call may leave to the manifest and the environment.
FRAGMENT

__forgejo_api__normalize_review_options() {
  @let "$1" __forgejo_api__normalize_review_options__ review_number issue_number owner repo

  __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__review_number"
  ! @defined "$__forgejo_api__normalize_review_options__chosen" && __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__issue_number"

  ! @defined "$__forgejo_api__normalize_review_options__owner" && __forgejo_api__normalize_review_options__owner="$(manifest_get org 2>/dev/null || echo '')"
  ! @defined "$__forgejo_api__normalize_review_options__repo" && __forgejo_api__normalize_review_options__repo="$(manifest_get repo 2>/dev/null || echo '')"

  @set "$1" \
    '.review_number'    "$__forgejo_api__normalize_review_options__chosen" \
    '.issue_number' "$__forgejo_api__normalize_review_options__chosen" \
    '.owner'        "$__forgejo_api__normalize_review_options__owner" \
    '.repo'         "$__forgejo_api__normalize_review_options__repo"
  __forgejo_api__normalize_review_options__status=$?
  @unlet __forgejo_api__normalize_review_options__ review_number issue_number owner repo
  return "$__forgejo_api__normalize_review_options__status"
}
