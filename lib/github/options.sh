#!/bin/sh

:<<'DOC'
The option constructors for GitHub calls, each populated with owner/repo from manifest.json.
DOC

new_github_release_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.token'      ""
}

new_github_upload_options() {
  @obj \
    '.owner'        "$(manifest_get org)" \
    '.repo'         "$(manifest_get repo)" \
    '.release_id'   "" \
    '.filename'     "" \
    '.filepath'     "" \
    '.token'        ""
}

new_github_dispatch_options() {
  @obj \
    '.owner'    "$(manifest_get org)" \
    '.repo'     "$(manifest_get repo)" \
    '.workflow' "" \
    '.ref'      "" \
    '.token'    ""
}

new_github_run_options() {
  @obj \
    '.owner'  "$(manifest_get org)" \
    '.repo'   "$(manifest_get repo)" \
    '.run_id' "" \
    '.token'  ""
}

new_github_repo_options() {
  @obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.tag'   "" \
    '.token' ""
}

:<<'DOC'
Fills the owner, repo and number a review call may leave out: the number from
whichever of review_number and issue_number is set, since a pull request is an
issue to GitHub, and the repository from the manifest.

Usage: __github_api__normalize_review_options "$options"
DOC
__github_api__normalize_review_options() {
  __github_api__normalize_review_options__number="$(@get "$1" '.review_number' '')"
  if ! @defined "$__github_api__normalize_review_options__number"; then
    __github_api__normalize_review_options__number="$(@get "$1" '.issue_number' '')"
  fi

  @set "$1" \
    '.review_number' "$__github_api__normalize_review_options__number" \
    '.issue_number'  "$__github_api__normalize_review_options__number" \
    '.owner'         "$(@get "$1" '.owner' "$(manifest_get org)")" \
    '.repo'          "$(@get "$1" '.repo' "$(manifest_get repo)")"
}
