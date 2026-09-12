#!/bin/sh

:<<'DOC'
Tags on a GitHub repository: whether one exists, and the v* and release tags it carries.
DOC

:<<'DOC'
Checks whether a tag ref exists on a GitHub repository.
Returns 0 if the tag exists, 1 otherwise.

Usage: github_tag_exists "$repo_options"
DOC
github_tag_exists() {
  __github_tag_exists__token="$(__github_api__validate_token "$1")" || return 1
  __github_tag_exists__http_opts="$(__github_api__http_opts "$__github_tag_exists__token")"
  __github_tag_exists__endpoint="$(__github_api__tag_ref_endpoint "$1")"

  http_get "$__github_tag_exists__endpoint" "$__github_tag_exists__http_opts" > /dev/null 2>&1
}

:<<'DOC'
Lists all v* tags on a GitHub repository.

Usage: github_list_tags "$repo_options"
DOC
github_list_tags() {
  __github_list_tags__owner="$(@get "$1" '.owner')"
  __github_list_tags__repo="$(@get "$1" '.repo')"
  __github_list_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_tags__http_opts="$(__github_api__http_opts "$__github_list_tags__token")"

  __github_list_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_tags__owner}/${__github_list_tags__repo}/tags?per_page=100" \
    "$__github_list_tags__http_opts")"

  @join "$(@filter "$(@pluck "$__github_list_tags__response" '.name')" 'startswith("v")')" "$__github_api__NL"
}

:<<'DOC'
Lists all release tag names on a GitHub repository.

Usage: github_list_release_tags "$repo_options"
DOC
github_list_release_tags() {
  __github_list_release_tags__owner="$(@get "$1" '.owner')"
  __github_list_release_tags__repo="$(@get "$1" '.repo')"
  __github_list_release_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_release_tags__http_opts="$(__github_api__http_opts "$__github_list_release_tags__token")"

  __github_list_release_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_release_tags__owner}/${__github_list_release_tags__repo}/releases?per_page=100" \
    "$__github_list_release_tags__http_opts")"

  @join "$(@pluck "$__github_list_release_tags__response" '.tag_name')" "$__github_api__NL"
}
