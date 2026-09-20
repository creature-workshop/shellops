#!/bin/sh

:<<'FRAGMENT'
The Forgejo endpoints: the API base, the route templates, and the renderer that fills a template from an options struct.
FRAGMENT

: <<'CONST'
The instance's canonical URL, which the run links an adaptor returns carry.
FORGEJO_API_BASE names another instance, and a site names the host it runs on.
CONST
__forgejo_api__BASE="${FORGEJO_API_BASE:-https://staging.creature-workshop.com}"

# CONST: The releases of a repository.
__forgejo_api__RELEASE_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases"

# CONST: The assets of a release, where a file is uploaded under its name.
__forgejo_api__UPLOAD_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"

# CONST: The pull requests of a repository.
__forgejo_api__PULL_REQUESTS_ENDPOINT="/api/v1/repos/:owner:/:repo:/pulls"

# CONST: One pull request, by number.
__forgejo_api__PULL_REQUEST_ENDPOINT="/api/v1/repos/:owner:/:repo:/pulls/:review_number:"

# CONST: The labels of a repository.
__forgejo_api__LABELS_ENDPOINT="/api/v1/repos/:owner:/:repo:/labels"

# CONST: One label, by id.
__forgejo_api__LABEL_ENDPOINT="/api/v1/repos/:owner:/:repo:/labels/:label_id:"

# CONST: The comments of an issue or pull request.
__forgejo_api__ISSUE_COMMENTS_ENDPOINT="/api/v1/repos/:owner:/:repo:/issues/:issue_number:/comments"

# CONST: Comments are addressed repo-wide, not under their issue, once you have the id.
__forgejo_api__ISSUE_COMMENT_ENDPOINT="/api/v1/repos/:owner:/:repo:/issues/comments/:comment_id:"

# CONST: How many comments one page of the comments list carries.
__forgejo_api__COMMENT_PAGE_LIMIT=50

# CONST: The repositories of an organization.
__forgejo_api__ORG_REPOS_ENDPOINT="/api/v1/orgs/:org:/repos"

# CONST: A file's content, raw, by path.
__forgejo_api__RAW_FILE_ENDPOINT="/api/v1/repos/:owner:/:repo:/raw/:filepath:"

# CONST: One commit, by sha.
__forgejo_api__GIT_COMMIT_ENDPOINT="/api/v1/repos/:owner:/:repo:/git/commits/:sha:"

# CONST: The user the token belongs to.
__forgejo_api__USER_ENDPOINT="/api/v1/user"

# CONST: The statuses recorded on a commit.
__forgejo_api__COMMIT_STATUSES_ENDPOINT="/api/v1/repos/:owner:/:repo:/statuses/:sha:"

: <<'CONST'
Forgejo Actions record no commit status, so a commit's runs are read from the
runs list filtered to it. The page is sized past the largest workflow set a
repository here runs on one push.
CONST
__forgejo_api__ACTION_RUNS_ENDPOINT="/api/v1/repos/:owner:/:repo:/actions/runs?head_sha=:sha:&limit=100"

: <<'CONST'
A generic package lives under its owner, not a repository, so the mirror of a
project need not exist for its files to be published here.
CONST
__forgejo_api__GENERIC_PACKAGE_FILE_ENDPOINT="/api/packages/:owner:/generic/:package:/:version:/:filename:"

# CONST: The directory of this adaptor's jq programs.
__forgejo_api__JQ_DIR="$SHELLOPS_DIR/lib/forgejo"

:<<'FUN'
Renders an endpoint template against an options struct. Every :marker: in
the template is filled from the options key of the same name, read with
@get; owner and repo fall back to the manifest's identity. The URL is built
under the instance the options' .host names, or this run's own instance
when they name none. The template drives the scan, so an endpoint builder
is one render call after its own validation.

  __forgejo_api__render_endpoint "$__forgejo_api__LABELS_ENDPOINT" '{"owner":"a","repo":"b","host":"https://forgejo.example"}'
    ->  https://forgejo.example/api/v1/repos/a/b/labels
FUN
__forgejo_api__render_endpoint() {
  __forgejo_api__render_endpoint__base="$(@get "$2" '.host' '')"
  if ! @defined "$__forgejo_api__render_endpoint__base"; then
    __forgejo_api__render_endpoint__base="$__forgejo_api__BASE"
  fi
  __forgejo_api__render_endpoint__url="${__forgejo_api__render_endpoint__base}${1}"
  __forgejo_api__render_endpoint__rest="$1"

  while :; do
    case "$__forgejo_api__render_endpoint__rest" in
      *:*:*)
        __forgejo_api__render_endpoint__key="${__forgejo_api__render_endpoint__rest#*:}"
        __forgejo_api__render_endpoint__key="${__forgejo_api__render_endpoint__key%%:*}"
        __forgejo_api__render_endpoint__rest="${__forgejo_api__render_endpoint__rest#*:"${__forgejo_api__render_endpoint__key}":}"
        ;;
      *)
        printf '%s\n' "$__forgejo_api__render_endpoint__url"
        return 0
        ;;
    esac

    case "$__forgejo_api__render_endpoint__key" in
      owner) __forgejo_api__render_endpoint__value="$(@get "$2" '.owner' "$(manifest_get org)")" ;;
      repo)  __forgejo_api__render_endpoint__value="$(@get "$2" '.repo' "$(manifest_get repo)")" ;;
      *)     __forgejo_api__render_endpoint__value="$(@get "$2" ".$__forgejo_api__render_endpoint__key" '')" ;;
    esac

    __forgejo_api__render_endpoint__url="$(string_replace "$__forgejo_api__render_endpoint__url" ":$__forgejo_api__render_endpoint__key:" "$__forgejo_api__render_endpoint__value")"
  done
}

__forgejo_api__release_endpoint() {
  @let "$1" __forgejo_api__release_endpoint__ owner repo
  if ! @defined "$__forgejo_api__release_endpoint__owner"; then
    error "Cannot format release endpoint. No owner is defined: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  if ! @defined "$__forgejo_api__release_endpoint__repo"; then
    error "Cannot format release endpoint. No repo is defined: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  @unlet __forgejo_api__release_endpoint__ owner repo
  __forgejo_api__render_endpoint "$__forgejo_api__RELEASE_ENDPOINT" "$1"
}

__forgejo_api__package_file_endpoint() {
  __forgejo_api__render_endpoint "$__forgejo_api__GENERIC_PACKAGE_FILE_ENDPOINT" "$1"
}

__forgejo_api__upload_endpoint() {
  __forgejo_api__render_endpoint "$__forgejo_api__UPLOAD_ENDPOINT" "$1"
}

__forgejo_api__pull_requests_endpoint() {
  @let "$1" __forgejo_api__pull_requests_endpoint__ owner repo
  @defined "$__forgejo_api__pull_requests_endpoint__owner" \
    || __forgejo_api__pull_requests_endpoint__owner="$(manifest_get org)"
  @defined "$__forgejo_api__pull_requests_endpoint__repo" \
    || __forgejo_api__pull_requests_endpoint__repo="$(manifest_get repo)"

  if ! @defined "$__forgejo_api__pull_requests_endpoint__owner" || ! @defined "$__forgejo_api__pull_requests_endpoint__repo"; then
    error "Cannot create pull requests endpoint. Missing owner or repo: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  @unlet __forgejo_api__pull_requests_endpoint__ owner repo
  __forgejo_api__render_endpoint "$__forgejo_api__PULL_REQUESTS_ENDPOINT" "$1"
}

__forgejo_api__pull_request_endpoint() {
  if ! @defined "$(@get "$1" '.review_number')"; then
    error "Cannot create PR endpoint. Pull request number is undefined"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__PULL_REQUEST_ENDPOINT" "$1"
}

__forgejo_api__comments_endpoint() {
  if ! @defined "$(@get "$1" '.issue_number')"; then
    error "Cannot create comments endpoint. Issue number is undefined"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__ISSUE_COMMENTS_ENDPOINT" "$1"
}

__forgejo_api__labels_endpoint() {
  @let "$1" __forgejo_api__labels_endpoint__ owner repo
  if ! @defined "$__forgejo_api__labels_endpoint__owner" || ! @defined "$__forgejo_api__labels_endpoint__repo"; then
    error "Cannot format labels endpoint. Missing owner or repo: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  @unlet __forgejo_api__labels_endpoint__ owner repo
  __forgejo_api__render_endpoint "$__forgejo_api__LABELS_ENDPOINT" "$1"
}

__forgejo_api__label_endpoint() {
  @let "$1" __forgejo_api__label_endpoint__ owner repo label_id
  if ! @defined "$__forgejo_api__label_endpoint__owner" || ! @defined "$__forgejo_api__label_endpoint__repo" || ! @defined "$__forgejo_api__label_endpoint__label_id"; then
    error "Cannot format label endpoint. Missing owner, repo, or label_id: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  @unlet __forgejo_api__label_endpoint__ owner repo label_id
  __forgejo_api__render_endpoint "$__forgejo_api__LABEL_ENDPOINT" "$1"
}

__forgejo_api__org_repos_endpoint() {
  if ! @defined "$(@get "$1" '.org')"; then
    error "Cannot format org repos endpoint. Missing org."
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__ORG_REPOS_ENDPOINT" "$1"
}

__forgejo_api__raw_file_endpoint() {
  @let "$1" __forgejo_api__raw_file_endpoint__ owner repo
  if ! @defined "$__forgejo_api__raw_file_endpoint__owner" || ! @defined "$__forgejo_api__raw_file_endpoint__repo"; then
    error "Cannot format raw file endpoint. Missing owner or repo."
    return 1
  fi

  @unlet __forgejo_api__raw_file_endpoint__ owner repo
  __forgejo_api__render_endpoint "$__forgejo_api__RAW_FILE_ENDPOINT" "$(@set "$1" '.filepath' "$2")"
}
