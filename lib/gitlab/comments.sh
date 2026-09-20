#!/bin/sh

:<<'FRAGMENT'
Comments on a GitLab merge request outside the forge contract.
FRAGMENT

:<<'PUB_FUN'
Creates a note on a GitLab merge request. Same workflow as the issue
variant but resolves the MR GID instead.

Usage: gitlab_create_mr_comment "$options" "$body"

  options must include .review_number (MR iid) and .token.
PUB_FUN
gitlab_create_mr_comment() {
  __gitlab_create_mr_comment__body="$2"

  __gitlab_create_mr_comment__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_mr_comment__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_create_mr_comment__iid="$(@get "$1" '.review_number')"
  if ! @defined "$__gitlab_create_mr_comment__iid"; then
    error "Cannot create MR comment. Missing review_number (MR iid)."
    return 1
  fi

  __gitlab_create_mr_comment__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_mr_comment__token")"

  __gitlab_create_mr_comment__id_query="$(__gitlab_api__load_graphql 'get-mr-id')" || return 1
  __gitlab_create_mr_comment__variables="$(@obj \
    '.projectPath' "$__gitlab_create_mr_comment__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_create_mr_comment__iid")"
  )"

  __gitlab_create_mr_comment__result="$(__gitlab_api__graphql "$__gitlab_create_mr_comment__id_query" "$__gitlab_create_mr_comment__variables" "$__gitlab_create_mr_comment__http_opts")" || return 1

  __gitlab_create_mr_comment__mr_gid="$(@get "$__gitlab_create_mr_comment__result" '.project.mergeRequest.id')"
  if ! @defined "$__gitlab_create_mr_comment__mr_gid"; then
    error "Could not resolve GitLab MR GID for !${__gitlab_create_mr_comment__iid} in ${__gitlab_create_mr_comment__project_path}"
    return 1
  fi

  __gitlab_create_mr_comment__create_query="$(__gitlab_api__load_graphql 'create-note')" || return 1
  __gitlab_create_mr_comment__create_variables="$(@obj \
    '.noteableId' "$__gitlab_create_mr_comment__mr_gid" \
    '.body'       "$__gitlab_create_mr_comment__body"
  )"

  __gitlab_create_mr_comment__create_result="$(__gitlab_api__graphql "$__gitlab_create_mr_comment__create_query" "$__gitlab_create_mr_comment__create_variables" "$__gitlab_create_mr_comment__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_create_mr_comment__create_result" 'createNote' || return 1

  @get "$__gitlab_create_mr_comment__create_result" '.createNote.note'
}
