#!/bin/sh

:<<'DOC'
The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct.
DOC

__github_api__BASE="https://api.github.com"
__github_api__UPLOAD_BASE="https://uploads.github.com"
__github_api__RELEASE_ENDPOINT="/repos/:owner:/:repo:/releases"
__github_api__UPLOAD_ENDPOINT="/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"
__github_api__DISPATCH_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/dispatches"
__github_api__WORKFLOW_RUNS_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/runs"
__github_api__RUN_ENDPOINT="/repos/:owner:/:repo:/actions/runs/:run_id:"
__github_api__TAG_REF_ENDPOINT="/repos/:owner:/:repo:/git/ref/tags/:tag:"
__github_api__RELEASE_BY_TAG_ENDPOINT="/repos/:owner:/:repo:/releases/tags/:tag:"
# Every Actions job on a commit is a check run on it, so one page answers for
# the whole set; a commit GitHub does not hold is a 422 here.
__github_api__CHECK_RUNS_ENDPOINT="/repos/:owner:/:repo:/commits/:sha:/check-runs?per_page=100"
__github_api__JQ_DIR="$SHELLOPS_DIR/lib/github"
__github_api__PULLS_ENDPOINT="/repos/:owner:/:repo:/pulls"
__github_api__PULL_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:"
__github_api__PULL_REVIEWS_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:/reviews"
__github_api__PULL_REVIEWERS_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:/requested_reviewers"
# A pull request is an issue for comments, labels and assignees.
__github_api__ISSUE_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:"
__github_api__ISSUE_COMMENTS_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/comments"
__github_api__ISSUE_COMMENT_ENDPOINT="/repos/:owner:/:repo:/issues/comments/:comment_id:"
__github_api__ISSUE_LABELS_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/labels"
__github_api__ISSUE_LABEL_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/labels/:label_name:"
__github_api__LABELS_ENDPOINT="/repos/:owner:/:repo:/labels"
# GitHub addresses a label by its name, not an id.
__github_api__LABEL_ENDPOINT="/repos/:owner:/:repo:/labels/:label_name:"
__github_api__ORG_REPOS_ENDPOINT="/orgs/:org:/repos"
__github_api__CONTENTS_ENDPOINT="/repos/:owner:/:repo:/contents/:filepath:"
__github_api__PAGE_LIMIT=100
__github_api__NL="
"

:<<'DOC'
Substitutes one :marker: in an endpoint template with the value read from
the options object at the same key.
DOC
__github_api__fill() {
  string_replace "$1" ":$2:" "$(@get "$3" ".$2")"
}

__github_api__release_endpoint() {
  __github_api__release_endpoint__endpoint="${__github_api__BASE}${__github_api__RELEASE_ENDPOINT}"
  __github_api__release_endpoint__endpoint="$(__github_api__fill "$__github_api__release_endpoint__endpoint" owner "$1")"
  __github_api__fill "$__github_api__release_endpoint__endpoint" repo "$1"
}

__github_api__upload_endpoint() {
  __github_api__upload_endpoint__endpoint="${__github_api__UPLOAD_BASE}${__github_api__UPLOAD_ENDPOINT}"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" owner "$1")"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" repo "$1")"
  __github_api__upload_endpoint__endpoint="$(__github_api__fill "$__github_api__upload_endpoint__endpoint" release_id "$1")"
  __github_api__fill "$__github_api__upload_endpoint__endpoint" filename "$1"
}

__github_api__dispatch_endpoint() {
  __github_api__dispatch_endpoint__endpoint="${__github_api__BASE}${__github_api__DISPATCH_ENDPOINT}"
  __github_api__dispatch_endpoint__endpoint="$(__github_api__fill "$__github_api__dispatch_endpoint__endpoint" owner "$1")"
  __github_api__dispatch_endpoint__endpoint="$(__github_api__fill "$__github_api__dispatch_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__dispatch_endpoint__endpoint" workflow "$1"
}

__github_api__run_endpoint() {
  __github_api__run_endpoint__endpoint="${__github_api__BASE}${__github_api__RUN_ENDPOINT}"
  __github_api__run_endpoint__endpoint="$(__github_api__fill "$__github_api__run_endpoint__endpoint" owner "$1")"
  __github_api__run_endpoint__endpoint="$(__github_api__fill "$__github_api__run_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__run_endpoint__endpoint" run_id "$1"
}

__github_api__tag_ref_endpoint() {
  __github_api__tag_ref_endpoint__endpoint="${__github_api__BASE}${__github_api__TAG_REF_ENDPOINT}"
  __github_api__tag_ref_endpoint__endpoint="$(__github_api__fill "$__github_api__tag_ref_endpoint__endpoint" owner "$1")"
  __github_api__tag_ref_endpoint__endpoint="$(__github_api__fill "$__github_api__tag_ref_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__tag_ref_endpoint__endpoint" tag "$1"
}

__github_api__release_by_tag_endpoint() {
  __github_api__render_endpoint "$__github_api__RELEASE_BY_TAG_ENDPOINT" "$1"
}

__github_api__check_runs_endpoint() {
  __github_api__check_runs_endpoint__endpoint="${__github_api__BASE}${__github_api__CHECK_RUNS_ENDPOINT}"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" owner "$1")"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__check_runs_endpoint__endpoint" sha "$1"
}

:<<'DOC'
Renders an endpoint template against an options struct: every :marker: in the
template is filled from the same-named options key, owner and repo falling back
to the manifest identity. A marker whose value carries a slash, a label name
such as role/platform, is percent-encoded so it stays one path segment.

  __github_api__render_endpoint "/repos/:owner:/:repo:/pulls/:review_number:" '{"owner":"a","repo":"b","review_number":"7"}'
    ->  https://api.github.com/repos/a/b/pulls/7
DOC
__github_api__render_endpoint() {
  __github_api__render_endpoint__url="${__github_api__BASE}${1}"
  __github_api__render_endpoint__rest="$1"

  while :; do
    case "$__github_api__render_endpoint__rest" in
      *:*:*)
        __github_api__render_endpoint__key="${__github_api__render_endpoint__rest#*:}"
        __github_api__render_endpoint__key="${__github_api__render_endpoint__key%%:*}"
        __github_api__render_endpoint__rest="${__github_api__render_endpoint__rest#*:"${__github_api__render_endpoint__key}":}"
        ;;
      *)
        printf '%s\n' "$__github_api__render_endpoint__url"
        return 0
        ;;
    esac

    case "$__github_api__render_endpoint__key" in
      owner) __github_api__render_endpoint__value="$(@get "$2" '.owner' "$(manifest_get org)")" ;;
      repo)  __github_api__render_endpoint__value="$(@get "$2" '.repo' "$(manifest_get repo)")" ;;
      label_name|filepath) __github_api__render_endpoint__value="$(http_encode "$(@get "$2" ".$__github_api__render_endpoint__key" '')")" ;;
      *)     __github_api__render_endpoint__value="$(@get "$2" ".$__github_api__render_endpoint__key" '')" ;;
    esac

    __github_api__render_endpoint__url="$(string_replace "$__github_api__render_endpoint__url" ":$__github_api__render_endpoint__key:" "$__github_api__render_endpoint__value")"
  done
}

:<<'DOC'
Renders template $2 against options $1 after checking that every key named in
$3 (space-separated) is set on them, failing with the options otherwise.

Usage: __github_api__endpoint "$options" "$__github_api__PULL_ENDPOINT" "review_number"
DOC
__github_api__endpoint() {
  for __github_api__endpoint__key in $3; do
    if ! @defined "$(@get "$1" ".$__github_api__endpoint__key" '')"; then
      error "Cannot build the endpoint: no $__github_api__endpoint__key in $(@dump "$1" 'del(.token)')"
      return 1
    fi
  done

  __github_api__render_endpoint "$2" "$1"
}
