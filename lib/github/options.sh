#!/bin/sh

:<<'FRAGMENT'
The option constructors for GitHub calls, each on a repository the manifest names unless the caller does.
FRAGMENT

:<<'FUN'
The base every GitHub call starts from: the repository, the manifest's org
and repo unless $1 and $2 name another, and an empty token.

Usage: __github_api__repository_options [owner] [repo]
FUN
__github_api__repository_options() {
  @patch "$(@obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.token' ""
  )" \
    '.owner' "${1:-}" \
    '.repo'  "${2:-}"
}

:<<'PUB_FUN'
Prints the options for creating a release on $1/$2.

Usage: new_github_release_options [owner] [repo]
PUB_FUN
new_github_release_options() {
  @set "$(__github_api__repository_options "${1:-}" "${2:-}")" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false
}

:<<'PUB_FUN'
Prints the options for uploading a release asset on $1/$2.

Usage: new_github_upload_options [owner] [repo]
PUB_FUN
new_github_upload_options() {
  @set "$(__github_api__repository_options "${1:-}" "${2:-}")" \
    '.release_id' "" \
    '.filename'   "" \
    '.filepath'   ""
}

:<<'PUB_FUN'
Prints the options for dispatching a workflow on $1/$2.

Usage: new_github_dispatch_options [owner] [repo]
PUB_FUN
new_github_dispatch_options() {
  @set "$(__github_api__repository_options "${1:-}" "${2:-}")" \
    '.workflow' "" \
    '.ref'      ""
}

:<<'PUB_FUN'
Prints the options for reading a workflow run on $1/$2.

Usage: new_github_run_options [owner] [repo]
PUB_FUN
new_github_run_options() {
  @set "$(__github_api__repository_options "${1:-}" "${2:-}")" \
    '.run_id' ""
}

:<<'PUB_FUN'
Prints the options for a tag on $1/$2.

Usage: new_github_repo_options [owner] [repo]
PUB_FUN
new_github_repo_options() {
  @set "$(__github_api__repository_options "${1:-}" "${2:-}")" \
    '.tag' ""
}

:<<'FUN'
Fills the owner, repo and number a review call may leave out: the number from
whichever of review_number and issue_number is set, since a pull request is an
issue to GitHub, and the repository from the manifest.

Usage: __github_api__normalize_review_options "$options"
FUN
__github_api__normalize_review_options() {
  @let "$1" __github_api__normalize_review_options__ review_number issue_number owner repo
  @defined "$__github_api__normalize_review_options__owner" \
    || __github_api__normalize_review_options__owner="$(manifest_get org)"
  @defined "$__github_api__normalize_review_options__repo" \
    || __github_api__normalize_review_options__repo="$(manifest_get repo)"

  __github_api__normalize_review_options__number="$__github_api__normalize_review_options__review_number"
  if ! @defined "$__github_api__normalize_review_options__number"; then
    __github_api__normalize_review_options__number="$__github_api__normalize_review_options__issue_number"
  fi

  @set "$1" \
    '.review_number' "$__github_api__normalize_review_options__number" \
    '.issue_number'  "$__github_api__normalize_review_options__number" \
    '.owner'         "$__github_api__normalize_review_options__owner" \
    '.repo'          "$__github_api__normalize_review_options__repo"
  __github_api__normalize_review_options__status=$?
  @unlet __github_api__normalize_review_options__ review_number issue_number owner repo
  return "$__github_api__normalize_review_options__status"
}
