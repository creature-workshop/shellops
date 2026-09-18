#!/bin/sh

:<<'FRAGMENT'
The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct.
FRAGMENT

# CONST: The API's origin.
__github_api__BASE="https://api.github.com"

# CONST: The origin release assets are uploaded to.
__github_api__UPLOAD_BASE="https://uploads.github.com"

# CONST: The releases of a repository.
__github_api__RELEASE_ENDPOINT="/repos/:owner:/:repo:/releases"

# CONST: The assets of a release, where a file is uploaded under its name.
__github_api__UPLOAD_ENDPOINT="/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"

# CONST: Where a workflow is dispatched.
__github_api__DISPATCH_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/dispatches"

# CONST: The runs of a workflow.
__github_api__WORKFLOW_RUNS_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/runs"

# CONST: One workflow run, by id.
__github_api__RUN_ENDPOINT="/repos/:owner:/:repo:/actions/runs/:run_id:"

# CONST: The git ref of a tag.
__github_api__TAG_REF_ENDPOINT="/repos/:owner:/:repo:/git/ref/tags/:tag:"

# CONST: The release a tag carries.
__github_api__RELEASE_BY_TAG_ENDPOINT="/repos/:owner:/:repo:/releases/tags/:tag:"

# CONST: One repository.
__github_api__REPO_ENDPOINT="/repos/:owner:/:repo:"

# CONST: One commit, by sha.
__github_api__COMMIT_ENDPOINT="/repos/:owner:/:repo:/commits/:sha:"

# CONST: The statuses recorded on a commit.
__github_api__COMMIT_STATUSES_ENDPOINT="/repos/:owner:/:repo:/statuses/:sha:"

: <<'CONST'
A commit's Actions runs are read from the runs list filtered to it, which a
fine-grained token's Actions read covers on a private repository. The page is
sized past the largest workflow set a repository here runs on one push.
CONST
__github_api__ACTION_RUNS_ENDPOINT="/repos/:owner:/:repo:/actions/runs?head_sha=:sha:&per_page=100"

# CONST: The directory of this adaptor's jq programs.
__github_api__JQ_DIR="$SHELLOPS_DIR/lib/github"

# CONST: The pull requests of a repository.
__github_api__PULLS_ENDPOINT="/repos/:owner:/:repo:/pulls"

# CONST: One pull request, by number.
__github_api__PULL_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:"

# CONST: The reviews of a pull request.
__github_api__PULL_REVIEWS_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:/reviews"

# CONST: The reviewers requested on a pull request.
__github_api__PULL_REVIEWERS_ENDPOINT="/repos/:owner:/:repo:/pulls/:review_number:/requested_reviewers"

# CONST: A pull request is an issue for comments, labels and assignees.
__github_api__ISSUE_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:"

# CONST: The comments of an issue or pull request.
__github_api__ISSUE_COMMENTS_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/comments"

# CONST: One comment, by id, addressed repo-wide.
__github_api__ISSUE_COMMENT_ENDPOINT="/repos/:owner:/:repo:/issues/comments/:comment_id:"

# CONST: The labels on an issue or pull request.
__github_api__ISSUE_LABELS_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/labels"

# CONST: One label on an issue or pull request, by name.
__github_api__ISSUE_LABEL_ENDPOINT="/repos/:owner:/:repo:/issues/:issue_number:/labels/:label_name:"

# CONST: The labels of a repository.
__github_api__LABELS_ENDPOINT="/repos/:owner:/:repo:/labels"

# CONST: GitHub addresses a label by its name, not an id.
__github_api__LABEL_ENDPOINT="/repos/:owner:/:repo:/labels/:label_name:"

# CONST: The repositories of an organization.
__github_api__ORG_REPOS_ENDPOINT="/orgs/:org:/repos"

# CONST: The user the token belongs to.
__github_api__USER_ENDPOINT="/user"

# CONST: A file's content, by path.
__github_api__CONTENTS_ENDPOINT="/repos/:owner:/:repo:/contents/:filepath:"

# CONST: How many items one page of a list carries.
__github_api__PAGE_LIMIT=100

# CONST: One newline, for joining a struct array into lines.
__github_api__NL="
"

:<<'FUN'
Substitutes one :marker: in an endpoint template with the value read from
the options object at the same key.
FUN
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

:<<'FUN'
Renders an endpoint template against an options struct: every :marker: in the
template is filled from the same-named options key, owner and repo falling back
to the manifest identity. A marker whose value carries a slash, a label name
such as role/platform, is percent-encoded so it stays one path segment.

  __github_api__render_endpoint "/repos/:owner:/:repo:/pulls/:review_number:" '{"owner":"a","repo":"b","review_number":"7"}'
    ->  https://api.github.com/repos/a/b/pulls/7
FUN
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

:<<'FUN'
Renders template $2 against options $1 after checking that every key named in
$3 (space-separated) is set on them, failing with the options otherwise.

Usage: __github_api__endpoint "$options" "$__github_api__PULL_ENDPOINT" "review_number"
FUN
__github_api__endpoint() {
  for __github_api__endpoint__key in $3; do
    if ! @defined "$(@get "$1" ".$__github_api__endpoint__key" '')"; then
      error "Cannot build the endpoint: no $__github_api__endpoint__key in $(@dump "$1" 'del(.token)')"
      return 1
    fi
  done

  __github_api__render_endpoint "$2" "$1"
}
