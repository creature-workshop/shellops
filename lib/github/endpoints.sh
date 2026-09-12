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
# Every Actions job on a commit is a check run on it, so one page answers for
# the whole set; a commit GitHub does not hold is a 422 here.
__github_api__CHECK_RUNS_ENDPOINT="/repos/:owner:/:repo:/commits/:sha:/check-runs?per_page=100"
__github_api__JQ_DIR="$SHELLOPS_DIR/lib/github"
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

__github_api__check_runs_endpoint() {
  __github_api__check_runs_endpoint__endpoint="${__github_api__BASE}${__github_api__CHECK_RUNS_ENDPOINT}"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" owner "$1")"
  __github_api__check_runs_endpoint__endpoint="$(__github_api__fill "$__github_api__check_runs_endpoint__endpoint" repo "$1")"
  __github_api__fill "$__github_api__check_runs_endpoint__endpoint" sha "$1"
}
