#!/usr/bin/env bash

:<<'DOC'
The GitHub adaptor: a @forge.github structural contract over api.github.com.
GitHub is asked by name, never selected as the forge a run is on, and answers
the release, upload and run roles; the workflow, run and tag functions beside
the contract are its own surface, outside the forge one.
DOC

import \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/string/api.sh" \
  "$SHELLOPS_DIR/lib/github/review_merge_command.sh" \
  "$SHELLOPS_DIR/lib/forge/base.sh" \
  "$SHELLOPS_DIR/lib/github/endpoints.sh" \
  "$SHELLOPS_DIR/lib/github/request.sh" \
  "$SHELLOPS_DIR/lib/github/options.sh" \
  "$SHELLOPS_DIR/lib/github/actions.sh" \
  "$SHELLOPS_DIR/lib/github/tags.sh"

:<<'DOC'
The github forge: the roles it implements are its inner @-functions, re-homed to
github_<role> when the forge facade loads the contract. The helpers live beside
this file, one per concern.
DOC
@forge.github() {
  :<<'DOC'
The GitHub API base URL, the mark that this adaptor is in the process.

Usage: github_api_base
DOC
  @api_base() {
    printf '%s\n' "$__github_api__BASE"
  }

  :<<'DOC'
Implements <forge>_run_status (lib/forge/base.sh) for GitHub, which is not
selectable as the active forge but is asked by name.

Usage: github_run_status "$run_options"
DOC
  @run_status() {
    __github_run_status__endpoint="$(__github_api__check_runs_endpoint "$1")"
    __github_run_status__auth="$(__forge_base__auth_header Bearer "$(@get "$1" '.token' '')")"
    __github_run_status__http_opts="$(@patch "$(@obj '.accept' "application/vnd.github+json")" '.auth' "$__github_run_status__auth")"

    __github_run_status__checks="$(__forge_base__probe "$__github_run_status__endpoint" "$__github_run_status__http_opts")" || return 1
    if ! @defined "$__github_run_status__checks"; then
      __forge_base__not_carried
      return 0
    fi

    @jq "$__github_api__JQ_DIR/run_status.jq" "$__github_run_status__checks"
  }

  :<<'DOC'
Creates a release via the GitHub API.

Usage: github_create_release "$release_options"
DOC
  @create_release() {
    __github_create_release__token="$(__github_api__validate_token "$1")" || return 1
    __github_create_release__http_opts="$(__github_api__http_opts "$__github_create_release__token")"
    __github_create_release__endpoint="$(__github_api__release_endpoint "$1")"
    __github_create_release__body="$(__github_api__release_body "$1")"

    http_post "$__github_create_release__endpoint" "$__github_create_release__body" "$__github_create_release__http_opts"
  }

  :<<'DOC'
Uploads a file as a release asset on GitHub.

Usage: github_upload_artifact "$upload_options"
DOC
  @upload_artifact() {
    __github_upload_artifact__filepath="$(@get "$1" '.filepath')"
    __github_upload_artifact__filename="$(@get "$1" '.filename')"
    __github_upload_artifact__token="$(__github_api__validate_token "$1")" || return 1

    if ! @defined "$__github_upload_artifact__filepath" || ! @defined "$__github_upload_artifact__filename"; then
      error "Incomplete file upload information. name: '$__github_upload_artifact__filename', path: '$__github_upload_artifact__filepath'"
      return 1
    fi

    __github_upload_artifact__endpoint="$(__github_api__upload_endpoint "$1")"
    __github_upload_artifact__http_opts="$(__github_api__http_opts "$__github_upload_artifact__token")"
    __github_upload_artifact__http_opts="$(@set "$__github_upload_artifact__http_opts" '.upload_mode' 'binary')"

    http_upload "$__github_upload_artifact__endpoint" "$__github_upload_artifact__filepath" "$__github_upload_artifact__http_opts"
  }
}
