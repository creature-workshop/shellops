#!/bin/sh

:<<'FRAGMENT'
Tags on a GitHub repository: whether one exists, the wait for a mirrored one to
arrive, and the v* and release tags it carries.
FRAGMENT

:<<'PUB_FUN'
Checks whether a tag ref exists on a GitHub repository.
Returns 0 if the tag exists, 1 otherwise.

Usage: github_tag_exists "$repo_options"
PUB_FUN
github_tag_exists() {
  __github_tag_exists__token="$(__github_api__validate_token "$1")" || return 1
  __github_tag_exists__http_opts="$(__github_api__http_opts "$__github_tag_exists__token")"
  __github_tag_exists__endpoint="$(__github_api__tag_ref_endpoint "$1")"

  http_get "$__github_tag_exists__endpoint" "$__github_tag_exists__http_opts" > /dev/null 2>&1
}

:<<'PUB_FUN'
Lists all v* tags on a GitHub repository.

Usage: github_list_tags "$repo_options"
PUB_FUN
github_list_tags() {
  @let "$1" __github_list_tags__ owner repo
  __github_list_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_tags__http_opts="$(__github_api__http_opts "$__github_list_tags__token")"

  __github_list_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_tags__owner}/${__github_list_tags__repo}/tags?per_page=100" \
    "$__github_list_tags__http_opts")"
  @unlet __github_list_tags__ owner repo

  @join "$(@filter "$(@pluck "$__github_list_tags__response" '.name')" 'startswith("v")')" "$__github_api__NL"
}

:<<'PUB_FUN'
Lists all release tag names on a GitHub repository.

Usage: github_list_release_tags "$repo_options"
PUB_FUN
github_list_release_tags() {
  @let "$1" __github_list_release_tags__ owner repo
  __github_list_release_tags__token="$(__github_api__validate_token "$1")" || return 1
  __github_list_release_tags__http_opts="$(__github_api__http_opts "$__github_list_release_tags__token")"

  __github_list_release_tags__response="$(http_get \
    "${__github_api__BASE}/repos/${__github_list_release_tags__owner}/${__github_list_release_tags__repo}/releases?per_page=100" \
    "$__github_list_release_tags__http_opts")"
  @unlet __github_list_release_tags__ owner repo

  @join "$(@pluck "$__github_list_release_tags__response" '.tag_name')" "$__github_api__NL"
}

:<<'PUB_FUN'
Prints true when the repository holds the tag .tag names and false when it
does not, which is an answer and not a failure: a mirrored tag arrives on the
mirror's own clock. A refusal that is not absence, a bad token say, fails
with the request's own message.

Usage: github_tag_carried "$repo_options"
PUB_FUN
github_tag_carried() {
  __github_tag_carried__token="$(__github_api__validate_token "$1")" || return 1
  __github_tag_carried__endpoint="$(__github_api__tag_ref_endpoint "$1")"
  __github_tag_carried__ref="$(__forge_base__probe "$__github_tag_carried__endpoint" "$(__github_api__http_opts "$__github_tag_carried__token")")" || return 1

  @succeeds @defined "$__github_tag_carried__ref"
}

:<<'PUB_FUN'
Waits until the repository holds the tag .tag names, looking every .interval
seconds for at most .timeout seconds, the ceiling a push mirror's update
window sets. Fails once the wait runs out, or when the repository cannot be
asked; it never creates the tag itself, since a tag GitHub does not carry is
one the mirror has not sent.

Usage: github_wait_for_tag "$repo_options"
PUB_FUN
github_wait_for_tag() {
  __github_wait_for_tag__tag="$(@get "$1" '.tag' '')"
  __github_wait_for_tag__timeout="$(@get "$1" '.timeout' 420)"
  __github_wait_for_tag__interval="$(@get "$1" '.interval' 15)"
  __github_wait_for_tag__polls="$(__forge_base__polls "$__github_wait_for_tag__timeout" "$__github_wait_for_tag__interval")"
  __github_wait_for_tag__poll=0

  while :; do
    __github_wait_for_tag__carried="$(github_tag_carried "$1")" || return 1
    __github_wait_for_tag__poll=$(( __github_wait_for_tag__poll + 1 ))

    if @is_true "$__github_wait_for_tag__carried"; then
      log "GitHub holds $__github_wait_for_tag__tag"
      return 0
    fi

    if [ "$__github_wait_for_tag__poll" -ge "$__github_wait_for_tag__polls" ]; then
      error "Timed out after ${__github_wait_for_tag__timeout}s waiting for the tag $__github_wait_for_tag__tag to reach GitHub"
      return 1
    fi

    sleep "$__github_wait_for_tag__interval"
  done
}
