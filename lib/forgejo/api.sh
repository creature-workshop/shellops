#!/bin/sh

:<<'DOC'
Forgejo API client for releases, pull requests, and label management.

Adaptor in the forge "sandwich" (see lib/forge/base.sh): implements the
forgejo_* contract that the lib/forge/api.sh facade dispatches to. Sources
the common base for the shared option constructors (forge_new_*_options).
DOC

import \
  "$SHELLOPS_DIR/lib/forge/base.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/markdown/api.sh" \
  "$SHELLOPS_DIR/lib/string/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/forgejo/review_merge_command.sh"

__forgejo_api__BASE="${FORGEJO_API_BASE:-https://creature-workshop.kernelle-soft.com}"
__forgejo_api__RELEASE_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases"
__forgejo_api__UPLOAD_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"
__forgejo_api__PULL_REQUESTS_ENDPOINT="/api/v1/repos/:owner:/:repo:/pulls"
__forgejo_api__PULL_REQUEST_ENDPOINT="/api/v1/repos/:owner:/:repo:/pulls/:review_number:"
__forgejo_api__LABELS_ENDPOINT="/api/v1/repos/:owner:/:repo:/labels"
__forgejo_api__LABEL_ENDPOINT="/api/v1/repos/:owner:/:repo:/labels/:label_id:"
__forgejo_api__ISSUE_COMMENTS_ENDPOINT="/api/v1/repos/:owner:/:repo:/issues/:issue_number:/comments"
# Comments are addressed repo-wide, not under their issue, once you have the id.
__forgejo_api__ISSUE_COMMENT_ENDPOINT="/api/v1/repos/:owner:/:repo:/issues/comments/:comment_id:"
__forgejo_api__COMMENT_PAGE_LIMIT=50
__forgejo_api__ORG_REPOS_ENDPOINT="/api/v1/orgs/:org:/repos"
__forgejo_api__RAW_FILE_ENDPOINT="/api/v1/repos/:owner:/:repo:/raw/:filepath:"
__forgejo_api__GIT_COMMIT_ENDPOINT="/api/v1/repos/:owner:/:repo:/git/commits/:sha:"
# Forgejo Actions record no commit status, so a commit's runs are read from the
# runs list filtered to it. The page is sized past the largest workflow set a
# repository here runs on one push.
__forgejo_api__ACTION_RUNS_ENDPOINT="/api/v1/repos/:owner:/:repo:/actions/runs?head_sha=:sha:&limit=100"
__forgejo_api__JQ_DIR="$SHELLOPS_DIR/lib/forgejo"

:<<'DOC'
Resolves the Forgejo API base URL from FORGEJO_API_BASE (same default as
internal requests use).

Usage: forgejo_api_base
DOC
forgejo_api_base() {
  printf '%s\n' "$__forgejo_api__BASE"
}

:<<'DOC'
Renders an endpoint template against an options struct: every :marker:
in the template is filled from the same-named options key via @get, with
owner/repo falling back to the manifest identity. The template drives the
scan, so endpoint builders reduce to validation plus one render call.
DOC
__forgejo_api__render_endpoint() {
  __forgejo_api__render_endpoint__url="${__forgejo_api__BASE}${1}"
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
  if ! @defined "$(@get "$1" '.owner')"; then
    error "Cannot format release endpoint. No owner is defined: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  if ! @defined "$(@get "$1" '.repo')"; then
    error "Cannot format release endpoint. No repo is defined: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__RELEASE_ENDPOINT" "$1"
}

__forgejo_api__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}

__forgejo_api__upload_endpoint() {
  __forgejo_api__render_endpoint "$__forgejo_api__UPLOAD_ENDPOINT" "$1"
}

__forgejo_api__pull_requests_endpoint() {
  if ! @defined "$(@get "$1" '.owner' "$(manifest_get org)")" \
    || ! @defined "$(@get "$1" '.repo' "$(manifest_get repo)")"; then
    error "Cannot create pull requests endpoint. Missing owner or repo: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__PULL_REQUESTS_ENDPOINT" "$1"
}

__forgejo_api__pull_request_endpoint() {
  if ! @defined "$(@get "$1" '.review_number')"; then
    error "Cannot create PR endpoint. Pull request number is undefined"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__PULL_REQUEST_ENDPOINT" "$1"
}

__forgejo_api__pull_request_body() {
  @dump "$1" '{title,head,base,body,assignees,labels} | with_entries(select(.value != "" and .value != null))'
}

:<<'DOC'
The title and body a caller asked to change, as Forgejo's REST fields. An empty
field is omitted so a PATCH never blanks one it was not given.
DOC
__forgejo_api__pull_request_update_body() {
  __forgejo_api__pull_request_update_body__title="$(@get "$1" '.title')"
  __forgejo_api__pull_request_update_body__body="$(@get "$1" '.body')"
  __forgejo_api__pull_request_update_body__out="$(@obj)"

  if @defined "$__forgejo_api__pull_request_update_body__title"; then
    __forgejo_api__pull_request_update_body__out="$(
      @set \
        "$__forgejo_api__pull_request_update_body__out" \
        '.title' \
        "$__forgejo_api__pull_request_update_body__title"
    )"
  fi

  if @defined "$__forgejo_api__pull_request_update_body__body"; then
    __forgejo_api__pull_request_update_body__out="$(
      @set \
        "$__forgejo_api__pull_request_update_body__out" \
        '.body' \
        "$__forgejo_api__pull_request_update_body__body"
    )"
  fi

  printf '%s\n' "$__forgejo_api__pull_request_update_body__out"
}

:<<'DOC'
Fetches pull request metadata from the Forgejo API.

Usage: forgejo_get_review '{"review_number":1, "token":"xxx"}'

  owner and repo fall back to manifest.json if not provided.
DOC
forgejo_get_review() {
  __forgejo_get_review__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_get_review__http_opts="$(__forgejo_api__http_opts "$__forgejo_get_review__token")"

  __forgejo_get_review__endpoint="$(__forgejo_api__pull_request_endpoint "$1")"
  if [ -z "$__forgejo_get_review__endpoint" ]; then
    error "Cannot create pull request endpoint for options: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  http_get "$__forgejo_get_review__endpoint" "$__forgejo_get_review__http_opts"
}

:<<'DOC'
Creates a pull request via the Forgejo API.

Usage: forgejo_create_review "$pull_request_options"

  pull_request_options must include .title, .head, .base, and .token.
DOC
forgejo_create_review() {
  __forgejo_create_review__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_create_review__endpoint="$(__forgejo_api__pull_requests_endpoint "$1")" || return 1
  __forgejo_create_review__body="$(__forgejo_api__pull_request_body "$1")"
  __forgejo_create_review__http_opts="$(__forgejo_api__http_opts "$__forgejo_create_review__token")"

  http_post "$__forgejo_create_review__endpoint" "$__forgejo_create_review__body" "$__forgejo_create_review__http_opts"
}

:<<'DOC'
Creates a release via the Forgejo API.

Usage: forgejo_create_release "\$release_options"
DOC
forgejo_create_release() {
  __forgejo_create_release__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_create_release__http_opts="$(__forgejo_api__http_opts "$__forgejo_create_release__token")"

  __forgejo_create_release__endpoint="$(__forgejo_api__release_endpoint "$1")"
  if [ -z "$__forgejo_create_release__endpoint" ]; then
    error "Cannot create release endpoint for options: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_create_release__body="$(__forgejo_api__release_body "$1")"
  if [ -z "$__forgejo_create_release__body" ]; then
    error "Cannot create release body for options: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  http_post "$__forgejo_create_release__endpoint" "$__forgejo_create_release__body" "$__forgejo_create_release__http_opts"
}

:<<'DOC'
Uploads a file as a release asset on Forgejo.

Usage: forgejo_upload_artifact "\$upload_options"
DOC
forgejo_upload_artifact() {
  __forgejo_upload_artifact__filepath="$(@get "$1" '.filepath')"
  __forgejo_upload_artifact__filename="$(@get "$1" '.filename')"
  if ! @defined "$__forgejo_upload_artifact__filepath" \
    || ! @defined "$__forgejo_upload_artifact__filename"; then
    error "Incomplete file upload information. name: '$__forgejo_upload_artifact__filename', path: '$__forgejo_upload_artifact__filepath'"
    return 1
  fi

  __forgejo_upload_artifact__token="$(__forgejo_api__validate_token "$1")" || return 1

  __forgejo_upload_artifact__endpoint="$(__forgejo_api__upload_endpoint "$1")"
  if [ -z "$__forgejo_upload_artifact__endpoint" ]; then
    error "Cannot create upload endpoint for options: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_upload_artifact__http_opts="$(__forgejo_api__http_opts "$__forgejo_upload_artifact__token")"
  __forgejo_upload_artifact__http_opts="$(@set "$__forgejo_upload_artifact__http_opts" '.form_field' 'attachment')"

  http_upload "$__forgejo_upload_artifact__endpoint" "$__forgejo_upload_artifact__filepath" "$__forgejo_upload_artifact__http_opts"
}

__forgejo_api__comments_endpoint() {
  if ! @defined "$(@get "$1" '.issue_number')"; then
    error "Cannot create comments endpoint. Issue number is undefined"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__ISSUE_COMMENTS_ENDPOINT" "$1"
}

:<<'DOC'
Lists all comments on a Forgejo issue/PR, handling pagination.

PRs are issues in Forgejo's API, so review_number and issue_number are
interchangeable.

Usage: forgejo_list_comments "$comment_options"

  comment_options must include .issue_number and .token
DOC
forgejo_list_comments() {
  __forgejo_list_comments__page=1
  __forgejo_list_comments__limit="$__forgejo_api__COMMENT_PAGE_LIMIT"
  __forgejo_list_comments__all_comments="$(@arr)"

  __forgejo_list_comments__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_list_comments__endpoint="$(__forgejo_api__comments_endpoint "$1")" || return 1
  __forgejo_list_comments__http_opts="$(__forgejo_api__http_opts "$__forgejo_list_comments__token")"

  while true; do
    __forgejo_list_comments__result="$(http_get "${__forgejo_list_comments__endpoint}?page=${__forgejo_list_comments__page}&limit=${__forgejo_list_comments__limit}" "$__forgejo_list_comments__http_opts")" || return 1
    __forgejo_list_comments__count="$(@len "$__forgejo_list_comments__result")"
    __forgejo_list_comments__all_comments="$(@concat "$__forgejo_list_comments__all_comments" "$__forgejo_list_comments__result")"

    if [ "$__forgejo_list_comments__count" -lt "$__forgejo_list_comments__limit" ]; then
      break
    fi
    __forgejo_list_comments__page=$((__forgejo_list_comments__page + 1))
  done

  echo "$__forgejo_list_comments__all_comments"
}

:<<'DOC'
Creates a comment on a Forgejo issue/PR.

Usage: forgejo_create_comment "$comment_options" "$body"

  comment_options must include .issue_number and .token
DOC
forgejo_create_comment() {
  __forgejo_create_comment__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_create_comment__endpoint="$(__forgejo_api__comments_endpoint "$1")" || return 1
  __forgejo_create_comment__http_opts="$(__forgejo_api__http_opts "$__forgejo_create_comment__token")"
  __forgejo_create_comment__payload="$(@obj '.body' "$2")"

  http_post "$__forgejo_create_comment__endpoint" "$__forgejo_create_comment__payload" "$__forgejo_create_comment__http_opts"
}

__forgejo_api__labels_endpoint() {
  if ! @defined "$(@get "$1" '.owner')" || ! @defined "$(@get "$1" '.repo')"; then
    error "Cannot format labels endpoint. Missing owner or repo: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__LABELS_ENDPOINT" "$1"
}

__forgejo_api__label_endpoint() {
  if ! @defined "$(@get "$1" '.owner')" \
    || ! @defined "$(@get "$1" '.repo')" \
    || ! @defined "$(@get "$1" '.label_id')"; then
    error "Cannot format label endpoint. Missing owner, repo, or label_id: $(@dump "$1" 'del(.token)')"
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__LABEL_ENDPOINT" "$1"
}

__forgejo_api__validate_token() {
  __forgejo_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__forgejo_api__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__forgejo_api__validate_token__token"
}

__forgejo_api__http_opts() {
  @obj '.auth' "token $1"
}

:<<'DOC'
Lists all repository labels, handling pagination automatically.

Usage: forgejo_list_labels "$label_options"
DOC
forgejo_list_labels() {
  __forgejo_list_labels__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_list_labels__endpoint="$(__forgejo_api__labels_endpoint "$1")" || return 1
  __forgejo_list_labels__http_opts="$(__forgejo_api__http_opts "$__forgejo_list_labels__token")"

  __forgejo_list_labels__page=1
  __forgejo_list_labels__limit=50
  __forgejo_list_labels__all_labels="$(@arr)"

  while true; do
    __forgejo_list_labels__query="page=${__forgejo_list_labels__page}&limit=${__forgejo_list_labels__limit}"
    __forgejo_list_labels__result="$(http_get "${__forgejo_list_labels__endpoint}?${__forgejo_list_labels__query}" "$__forgejo_list_labels__http_opts")" || return 1

    __forgejo_list_labels__count="$(@len "$__forgejo_list_labels__result")"
    __forgejo_list_labels__all_labels="$(@concat "$__forgejo_list_labels__all_labels" "$__forgejo_list_labels__result")"

    if [ "$__forgejo_list_labels__count" -lt "$__forgejo_list_labels__limit" ]; then
      break
    fi
    __forgejo_list_labels__page=$((__forgejo_list_labels__page + 1))
  done

  echo "$__forgejo_list_labels__all_labels"
}

:<<'DOC'
Creates a label on the repository.

Usage: forgejo_create_label "$label_options" "$label_data"

  label_data is a JSON object with: name, color, description
DOC
forgejo_create_label() {
  __forgejo_create_label__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_create_label__endpoint="$(__forgejo_api__labels_endpoint "$1")" || return 1
  __forgejo_create_label__http_opts="$(__forgejo_api__http_opts "$__forgejo_create_label__token")"
  __forgejo_create_label__body="$(@dump "$2" '{name, color, description}')"

  http_post "$__forgejo_create_label__endpoint" "$__forgejo_create_label__body" "$__forgejo_create_label__http_opts"
}

:<<'DOC'
Updates a label on the repository.

Usage: forgejo_edit_label "$label_options" "$edit_data"

  label_options must include .label_id
  edit_data is a JSON object with any of: name, color, description, is_archived
DOC
forgejo_edit_label() {
  __forgejo_edit_label__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_edit_label__endpoint="$(__forgejo_api__label_endpoint "$1")" || return 1
  __forgejo_edit_label__http_opts="$(__forgejo_api__http_opts "$__forgejo_edit_label__token")"

  http_patch "$__forgejo_edit_label__endpoint" "$2" "$__forgejo_edit_label__http_opts"
}

:<<'DOC'
Lists all non-archived repositories in the organization, handling pagination.

Usage: forgejo_list_org_repos "$org_options"
DOC
forgejo_list_org_repos() {
  __forgejo_list_org_repos__page=1
  __forgejo_list_org_repos__limit=50
  __forgejo_list_org_repos__all_repos="$(@arr)"

  __forgejo_list_org_repos__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_list_org_repos__endpoint="$(__forgejo_api__org_repos_endpoint "$1")" || return 1
  __forgejo_list_org_repos__http_opts="$(__forgejo_api__http_opts "$__forgejo_list_org_repos__token")"

  while true; do
    __forgejo_list_org_repos__result="$(
      http_get "${__forgejo_list_org_repos__endpoint}?page=${__forgejo_list_org_repos__page}&limit=${__forgejo_list_org_repos__limit}" "$__forgejo_list_org_repos__http_opts"
    )" || return 1

    __forgejo_list_org_repos__filtered="$(@filter "$__forgejo_list_org_repos__result" '.archived == false')"
    __forgejo_list_org_repos__all_repos="$(@concat "$__forgejo_list_org_repos__all_repos" "$__forgejo_list_org_repos__filtered")"
    __forgejo_list_org_repos__count="$(@len "$__forgejo_list_org_repos__result")"

    if [ "$__forgejo_list_org_repos__count" -lt "$__forgejo_list_org_repos__limit" ]; then
      break
    fi
    __forgejo_list_org_repos__page=$((__forgejo_list_org_repos__page + 1))
  done

  echo "$__forgejo_list_org_repos__all_repos"
}

:<<'DOC'
Fetches a raw file from a repository. Returns the file content or fails
if the file does not exist.

Usage: forgejo_get_raw_file "$options" "$filepath"

  options must include .owner and .repo
DOC
forgejo_get_raw_file() {
  __forgejo_get_raw_file__token="$(__forgejo_api__validate_token "$1")" || return 1
  __forgejo_get_raw_file__endpoint="$(__forgejo_api__raw_file_endpoint "$1" "$2")" || return 1
  __forgejo_get_raw_file__http_opts="$(__forgejo_api__http_opts "$__forgejo_get_raw_file__token")"

  http_get "$__forgejo_get_raw_file__endpoint" "$__forgejo_get_raw_file__http_opts"
}

__forgejo_api__org_repos_endpoint() {
  if ! @defined "$(@get "$1" '.org')"; then
    error "Cannot format org repos endpoint. Missing org."
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__ORG_REPOS_ENDPOINT" "$1"
}

__forgejo_api__raw_file_endpoint() {
  if ! @defined "$(@get "$1" '.owner')" || ! @defined "$(@get "$1" '.repo')"; then
    error "Cannot format raw file endpoint. Missing owner or repo."
    return 1
  fi

  __forgejo_api__render_endpoint "$__forgejo_api__RAW_FILE_ENDPOINT" "$(@set "$1" '.filepath' "$2")"
}

__forgejo_api__normalize_review_options() {
  __forgejo_api__normalize_review_options__pr_num="$(@get "$1" '.review_number' '')"
  __forgejo_api__normalize_review_options__issue_num="$(@get "$1" '.issue_number' '')"

  __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__pr_num"
  [ -z "$__forgejo_api__normalize_review_options__chosen" ] && __forgejo_api__normalize_review_options__chosen="$__forgejo_api__normalize_review_options__issue_num"

  __forgejo_api__normalize_review_options__owner="$(@get "$1" '.owner' '')"
  __forgejo_api__normalize_review_options__repo="$(@get "$1" '.repo' '')"
  @defined "$__forgejo_api__normalize_review_options__owner" \
    || __forgejo_api__normalize_review_options__owner="$(manifest_get org 2>/dev/null || echo '')"
  @defined "$__forgejo_api__normalize_review_options__repo" \
    || __forgejo_api__normalize_review_options__repo="$(manifest_get repo 2>/dev/null || echo '')"

  @set "$1" \
    '.review_number'    "$__forgejo_api__normalize_review_options__chosen" \
    '.issue_number' "$__forgejo_api__normalize_review_options__chosen" \
    '.owner'        "$__forgejo_api__normalize_review_options__owner" \
    '.repo'         "$__forgejo_api__normalize_review_options__repo"
}

forgejo_list_review_comments() {
  forgejo_list_comments "$(__forgejo_api__normalize_review_options "$1")"
}

forgejo_create_review_comment() {
  forgejo_create_comment "$(__forgejo_api__normalize_review_options "$1")" "$2"
}

:<<'DOC'
Prints true when the comment is a reply to another, false otherwise.

Forgejo's comments are a flat list with no parent link, so a reply leaves no
structural trace and this has to read the convention instead: quoting what you
are answering. That makes the answer a good guess rather than a fact, and it is
wrong in the one direction you would expect -- someone quoting for emphasis
looks like they are replying.

Erring that way is the safe side. A caller uses this to decide how much of a
comment its author actually wrote, and mistaking emphasis for a reply drops a
quotation the author did not write either way.

Usage: forgejo_comment_is_reply "$comment"
DOC
forgejo_comment_is_reply() {
  printf '%s\n' "$(@get "$1" '.body' '')" | markdown_has_leading_quote
}

:<<'DOC'
Replaces the body of an existing comment on a pull request.

Usage: forgejo_update_review_comment "$options" "$body"

  options must include .comment_id and .token. Forgejo addresses a comment by
  its own id, so no pull-request number is needed.
DOC
forgejo_update_review_comment() {
  __forgejo_update_review_comment__options="$(__forgejo_api__normalize_review_options "$1")"
  __forgejo_update_review_comment__token="$(__forgejo_api__validate_token "$__forgejo_update_review_comment__options")" || return 1

  if ! @defined "$(@get "$__forgejo_update_review_comment__options" '.comment_id')"; then
    error "forgejo_update_review_comment: missing comment_id"
    return 1
  fi

  __forgejo_update_review_comment__endpoint="$(__forgejo_api__render_endpoint \
    "$__forgejo_api__ISSUE_COMMENT_ENDPOINT" "$__forgejo_update_review_comment__options")"
  __forgejo_update_review_comment__http_opts="$(__forgejo_api__http_opts "$__forgejo_update_review_comment__token")"

  http_patch \
    "$__forgejo_update_review_comment__endpoint" \
    "$(@set "$(@obj)" '.body' "$2")" \
    "$__forgejo_update_review_comment__http_opts"
}

:<<'DOC'
Removes a comment from a pull request.

Usage: forgejo_delete_review_comment "$options"

  options must include .comment_id and .token. Forgejo addresses a comment by
  its own id, so no pull-request number is needed.
DOC
forgejo_delete_review_comment() {
  __forgejo_delete_review_comment__options="$(__forgejo_api__normalize_review_options "$1")"
  __forgejo_delete_review_comment__token="$(__forgejo_api__validate_token "$__forgejo_delete_review_comment__options")" || return 1

  if ! @defined "$(@get "$__forgejo_delete_review_comment__options" '.comment_id')"; then
    error "forgejo_delete_review_comment: missing comment_id"
    return 1
  fi

  __forgejo_delete_review_comment__endpoint="$(__forgejo_api__render_endpoint \
    "$__forgejo_api__ISSUE_COMMENT_ENDPOINT" "$__forgejo_delete_review_comment__options")"
  __forgejo_delete_review_comment__http_opts="$(__forgejo_api__http_opts "$__forgejo_delete_review_comment__token")"

  http_delete \
    "$__forgejo_delete_review_comment__endpoint" \
    "$__forgejo_delete_review_comment__http_opts"
}

:<<'DOC'
Updates a pull request's title, description, or both.

Usage: forgejo_update_review "$options"

  options must include .review_number and .token, plus at least one of .title and
  .body.

An empty field means "leave this alone", not "clear it", matching
forgejo_create_review's own body filter and keeping a description-only
update from blanking the title that forge_new_review_options pre-filled
with "".
DOC
forgejo_update_review() {
  __forgejo_update_review__options="$(__forgejo_api__normalize_review_options "$1")"
  __forgejo_update_review__token="$(__forgejo_api__validate_token "$__forgejo_update_review__options")" || return 1

  __forgejo_update_review__endpoint="$(__forgejo_api__pull_request_endpoint \
    "$__forgejo_update_review__options")" || return 1

  __forgejo_update_review__body="$(
    __forgejo_api__pull_request_update_body "$__forgejo_update_review__options"
  )"
  if [ "$(@len "$(@keys "$__forgejo_update_review__body")")" -eq 0 ]; then
    error "forgejo_update_review: nothing to update (expected title or body)"
    return 1
  fi

  __forgejo_update_review__http_opts="$(__forgejo_api__http_opts "$__forgejo_update_review__token")"

  http_patch \
    "$__forgejo_update_review__endpoint" \
    "$__forgejo_update_review__body" \
    "$__forgejo_update_review__http_opts"
}

:<<'DOC'
Prints the pull-request numbers referenced in the given commit-message text,
one per line. Recognizes the "(#123)" suffix Forgejo appends to squash and
merge commit subjects.

Usage: forgejo_code_review_refs "$commit_text"
DOC
forgejo_code_review_refs() {
  printf '%s\n' "$1" \
    | grep -oE '\(#[0-9]+\)' \
    | tr -d '(#)' \
    || true
}

forgejo_merged_reviews_since() {
  error "forge_merged_reviews_since is not implemented for Forgejo"
  return 1
}

: <<'DOC'
The number of the pull request this run is building, or nothing when it is
building a branch.

Forgejo Actions mirrors GitHub, which carries the number in the event payload at
$GITHUB_EVENT_PATH rather than in a variable of its own: a pull_request event
names it under .pull_request, and a payload whose subject is the review itself
names it at the top level.

Usage: review="$(forgejo_current_review)"   # -> 42, or ""
DOC
forgejo_current_review() {
  [ -n "${GITHUB_EVENT_PATH:-}" ] || return 0
  [ -f "$GITHUB_EVENT_PATH" ] || return 0

  __forgejo_current_review__event="$(cat "$GITHUB_EVENT_PATH")"
  @get "$__forgejo_current_review__event" '.pull_request.number' '.number' ''
}

forgejo_review_labels() {
  error "forge_review_labels is not implemented for Forgejo"
  return 1
}

: <<'DOC'
Label changes on a pull request are not implemented for Forgejo, whose update
takes label ids rather than names.
DOC
forgejo_reconcile_review_labels() {
  error "forge_reconcile_review_labels is not implemented for Forgejo"
  return 1
}

: <<'DOC'
The Forgejo repository's default branch, resolved from git (Forgejo CI exposes no
dedicated default-branch variable).

Usage: forgejo_default_branch   # -> main
DOC
forgejo_default_branch() {
  git_default_branch
}

: <<'DOC'
The commit range this run was triggered for, or nothing when there is no
baseline to compare against.

Forgejo Actions mirrors GitHub's variables, which is where these names come
from. GITHUB_EVENT_BEFORE is the weak half: GitHub itself carries the pushed-from
commit in the event payload at $GITHUB_EVENT_PATH rather than a variable of that
name, as .scripts/has-bash-changes reads it. Reviving the Forgejo path means
confirming which of the two its runner actually sets.

Usage: range="$(forgejo_pushed_range)"   # -> abc123..def456, or ""
DOC
forgejo_pushed_range() {
  __forge_base__range "${GITHUB_EVENT_BEFORE:-}" "${GITHUB_SHA:-HEAD}"
}

: <<'DOC'
Review hand-back is unimplemented here: Forgejo's review-state semantics are
unverified against a live host, so these fail rather than guess.
DOC

forgejo_reviews_awaiting_author() {
  error "forgejo_reviews_awaiting_author: not implemented on the Forgejo backend."
  return 1
}

forgejo_request_review() {
  error "forgejo_request_review: not implemented on the Forgejo backend."
  return 1
}

:<<'DOC'
Prints the reference a pull request is written as in prose and commit
messages: its number behind a hash.

Usage: forgejo_review_ref 12  # -> #12
DOC
forgejo_review_ref() {
  printf '#%s\n' "$1"
}

:<<'DOC'
A username as a Forgejo mention: the markup that makes Forgejo notify that
user. Plain markup, not review-state API, so it is not stubbed with the two
above.

Usage: forgejo_mention "jerrod"   # -> @jerrod
DOC
forgejo_mention() {
  printf '@%s\n' "$1"
}

:<<'DOC'
Implements <forge>_run_status (lib/forge/base.sh). Whether Forgejo holds the
commit is one request and its runs on it are another, since the runs list
answers an unknown commit with an empty page rather than a refusal.

Usage: forgejo_run_status "$run_options"
DOC
forgejo_run_status() {
  __forgejo_run_status__auth="$(__forge_base__auth_header token "$(@get "$1" '.token' '')")"
  __forgejo_run_status__http_opts="$(@patch "$(@obj)" '.auth' "$__forgejo_run_status__auth")"

  __forgejo_run_status__commit_endpoint="$(__forgejo_api__render_endpoint "$__forgejo_api__GIT_COMMIT_ENDPOINT" "$1")"
  __forgejo_run_status__commit="$(__forge_base__probe "$__forgejo_run_status__commit_endpoint" "$__forgejo_run_status__http_opts")" || return 1
  if ! @defined "$__forgejo_run_status__commit"; then
    __forge_base__not_carried
    return 0
  fi

  __forgejo_run_status__runs_endpoint="$(__forgejo_api__render_endpoint "$__forgejo_api__ACTION_RUNS_ENDPOINT" "$1")"
  __forgejo_run_status__runs="$(http_get "$__forgejo_run_status__runs_endpoint" "$__forgejo_run_status__http_opts")" || return 1

  @jq "$__forgejo_api__JQ_DIR/run_status.jq" "$__forgejo_run_status__runs"
}
