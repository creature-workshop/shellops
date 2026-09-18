#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

:<<'MODULE'
Linear API client for issue queries, label management, and workflow operations.
Built on graphql/api.sh for query execution.

Operations are defined in lib/graphql/linear/*.graphql and loaded at
call time via graphql_load.
MODULE

import \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/graphql/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

__linear_api__ENDPOINT="https://api.linear.app/graphql"
__linear_api__SERVICE="linear"

# The token reaches this client as an option, but LINEAR_API_KEY is where it
# comes from: an action reads that variable in order to call the operations
# below, so importing them is what says a run needs it.
fingerprint_secret LINEAR_API_KEY

:<<'PUB_FUN'
Creates default Linear options.

Usage: new_linear_options
PUB_FUN
new_linear_options() {
  @obj \
    '.token' ""
}

:<<'PUB_FUN'
Creates a default attachment object for linear_add_attachment.

Usage:
  att="$(@set "$(new_attachment)" '.title' "repo" '.url' "https://...")"
PUB_FUN
new_attachment() {
  @obj\
    '.title' "" \
    '.url' ""
}

__linear_api__validate_token() {
  __linear_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__linear_api__validate_token__token"; then
    error "No Linear API token set"
    return 1
  fi

  echo "$__linear_api__validate_token__token"
}

__linear_api__http_opts() {
  @obj '.auth' "$1"
}

__linear_api__check_success() {
  __linear_api__check_success__success="$(@get "$1" ".$2.success")"
  if [ "$__linear_api__check_success__success" != "true" ]; then
    error "Linear $2 failed"
    return 1
  fi
}

:<<'PUB_FUN'
Fetches a Linear issue by its identifier (e.g. "SHSH-48").

Returns a JSON object with: identifier, url, title, description, priority,
priorityLabel, state, and labels.

Usage: linear_get_issue "$issue_id" "$options"
PUB_FUN
linear_get_issue() {
  __linear_get_issue__token="$(__linear_api__validate_token "$2")" || return 1
  __linear_get_issue__http_opts="$(__linear_api__http_opts "$__linear_get_issue__token")"
  __linear_get_issue__query="$(graphql_load "$__linear_api__SERVICE" "get-issue")" || return 1
  __linear_get_issue__variables="$(@obj '.id' "$1")"

  __linear_get_issue__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_get_issue__http_opts" \
      "$__linear_get_issue__query" \
      "$__linear_get_issue__variables"
  )" || return 1

  @get "$__linear_get_issue__result" '.issue'
}

:<<'PUB_FUN'
Fetches each of IDENTIFIERS, as a struct array of issues.

An identifier Linear will not answer for is logged and left out rather than
failing the batch: one deleted or mistyped reference among ten should cost that
one reference. The array is therefore no longer than IDENTIFIERS.

Usage: linear_get_issues "$identifiers" "$options"
PUB_FUN
linear_get_issues() {
  @reduce __linear_api__collect_issue "$1" "$(@arr)" "$2"
}

__linear_api__collect_issue() {
  __linear_api__collect_issue__ref="$(@unwrap "$2")"
  __linear_api__collect_issue__issue="$(
    linear_get_issue "$__linear_api__collect_issue__ref" "$3" 2>/dev/null || true
  )"

  if ! @defined "$__linear_api__collect_issue__issue"; then
    log "  Could not fetch ${__linear_api__collect_issue__ref}, skipping."
    printf '%s\n' "$1"
    return 0
  fi

  @push "$1" "$__linear_api__collect_issue__issue"
}

:<<'PUB_FUN'
Lists all teams in the workspace, including their workflow states.

Returns a JSON array of team objects with: id, name, key, states.

Usage: linear_list_teams "$options"
PUB_FUN
linear_list_teams() {
  __linear_list_teams__token="$(__linear_api__validate_token "$1")" || return 1
  __linear_list_teams__http_opts="$(__linear_api__http_opts "$__linear_list_teams__token")"
  __linear_list_teams__query="$(graphql_load "$__linear_api__SERVICE" "list-teams")" || return 1

  __linear_list_teams__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_list_teams__http_opts" \
      "$__linear_list_teams__query"
  )" || return 1

  @get "$__linear_list_teams__result" '.teams.nodes'
}

:<<'PUB_FUN'
Lists untriaged issues scoped to the given team IDs. Paginated.

Excludes issues that are completed, cancelled, started, or already
carry a blizz/* label.

Returns a JSON array of issue objects.

Usage: linear_list_untriaged_issues "$options" "$team_ids_json"
PUB_FUN
linear_list_untriaged_issues() {
  __linear_list_untriaged_issues__token="$(__linear_api__validate_token "$1")" || return 1
  __linear_list_untriaged_issues__http_opts="$(__linear_api__http_opts "$__linear_list_untriaged_issues__token")"
  __linear_list_untriaged_issues__query="$(graphql_load "$__linear_api__SERVICE" "list-untriaged-issues")" || return 1
  __linear_list_untriaged_issues__variables="$(@obj '.teamIds' "$2")"

  graphql_paginate \
    "$__linear_api__ENDPOINT" \
    "$__linear_list_untriaged_issues__http_opts" \
    "$__linear_list_untriaged_issues__query" \
    "$__linear_list_untriaged_issues__variables" \
    '.issues'
}

:<<'PUB_FUN'
Returns the current labels attached to an issue.

Returns a JSON array of {id, name} objects.

Usage: linear_get_issue_labels "$issue_id" "$options"
PUB_FUN
linear_get_issue_labels() {
  __linear_get_issue_labels__token="$(__linear_api__validate_token "$2")" || return 1
  __linear_get_issue_labels__http_opts="$(__linear_api__http_opts "$__linear_get_issue_labels__token")"
  __linear_get_issue_labels__query="$(graphql_load "$__linear_api__SERVICE" "get-issue-labels")" || return 1
  __linear_get_issue_labels__variables="$(@obj '.id' "$1")"

  __linear_get_issue_labels__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_get_issue_labels__http_opts" \
      "$__linear_get_issue_labels__query" \
      "$__linear_get_issue_labels__variables"
  )" || return 1

  @get "$__linear_get_issue_labels__result" '.issue.labels.nodes'
}

:<<'PUB_FUN'
Lists all workspace-level issue labels. Paginated.

Returns a JSON array of {id, name, color} objects.

Usage: linear_list_labels "$options"
PUB_FUN
linear_list_labels() {
  __linear_list_labels__token="$(__linear_api__validate_token "$1")" || return 1
  __linear_list_labels__http_opts="$(__linear_api__http_opts "$__linear_list_labels__token")"
  __linear_list_labels__query="$(graphql_load "$__linear_api__SERVICE" "list-labels")" || return 1

  graphql_paginate \
    "$__linear_api__ENDPOINT" \
    "$__linear_list_labels__http_opts" \
    "$__linear_list_labels__query" \
    "$(@obj)" \
    '.issueLabels'
}

:<<'PUB_FUN'
Creates a comment on a Linear issue.

Usage: linear_add_comment "$issue_id" "$body" "$options"
PUB_FUN
linear_add_comment() {
  __linear_add_comment__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_add_comment__http_opts="$(__linear_api__http_opts "$__linear_add_comment__token")"
  __linear_add_comment__query="$(graphql_load "$__linear_api__SERVICE" "comment-create")" || return 1
  __linear_add_comment__variables="$(@obj '.issueId' "$1" '.body' "$2")"

  __linear_add_comment__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_add_comment__http_opts" \
      "$__linear_add_comment__query" \
      "$__linear_add_comment__variables"
  )" || return 1

  __linear_api__check_success "$__linear_add_comment__result" "commentCreate"
}

:<<'PUB_FUN'
Creates an issue on a Linear team and prints what was created
({id, identifier, url, title}).

Usage: linear_create_issue "$team_id" "$title" "$description" "$options"
PUB_FUN
linear_create_issue() {
  __linear_create_issue__token="$(__linear_api__validate_token "$4")" || return 1
  __linear_create_issue__http_opts="$(__linear_api__http_opts "$__linear_create_issue__token")"
  __linear_create_issue__query="$(graphql_load "$__linear_api__SERVICE" "issue-create")" || return 1
  __linear_create_issue__variables="$(@obj \
    '.teamId' "$1" \
    '.title' "$2" \
    '.description' "$3"
  )"

  __linear_create_issue__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_create_issue__http_opts" \
      "$__linear_create_issue__query" \
      "$__linear_create_issue__variables"
  )" || return 1

  __linear_api__check_success "$__linear_create_issue__result" "issueCreate" || return 1
  @get "$__linear_create_issue__result" '.issueCreate.issue'
}

:<<'PUB_FUN'
Creates or updates an attachment on a Linear issue.

URL is idempotent per issue — re-creating with the same URL updates the
existing attachment instead of duplicating.

Attachment object fields:
  .title     (required) Display title for the attachment card
  .url       (required) Link URL — idempotent key per issue
  .subtitle  (optional) Subtitle text below the title
  .metadata  (optional) JSON object stored as structured metadata

Usage:
  attachment="$(@set '{}' '.title' "repo" '.url' "https://..." '.subtitle' "info" '.metadata' "$meta")"
  linear_add_attachment "$issue_id" "$attachment" "$options"
PUB_FUN
linear_add_attachment() {
  __linear_add_attachment__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_add_attachment__http_opts="$(__linear_api__http_opts "$__linear_add_attachment__token")"
  __linear_add_attachment__query="$(graphql_load "$__linear_api__SERVICE" "attachment-create")" || return 1
  __linear_add_attachment__variables="$(@set "$2" '.issueId' "$1")"

  __linear_add_attachment__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_add_attachment__http_opts" \
      "$__linear_add_attachment__query" \
      "$__linear_add_attachment__variables"
  )" || return 1

  __linear_api__check_success "$__linear_add_attachment__result" "attachmentCreate"
}

:<<'PUB_FUN'
Creates a workspace-level issue label.

Returns the created label object with id and name.

Usage: linear_create_label "$name" "$color" "$options"
PUB_FUN
linear_create_label() {
  __linear_create_label__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_create_label__http_opts="$(__linear_api__http_opts "$__linear_create_label__token")"
  __linear_create_label__query="$(graphql_load "$__linear_api__SERVICE" "label-create")" || return 1
  __linear_create_label__variables="$(@obj '.name' "$1" '.color' "$2")"

  __linear_create_label__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_create_label__http_opts" \
      "$__linear_create_label__query" \
      "$__linear_create_label__variables"
  )" || return 1

  __linear_api__check_success "$__linear_create_label__result" "issueLabelCreate" || return 1
  @get "$__linear_create_label__result" '.issueLabelCreate.issueLabel'
}

:<<'PUB_FUN'
Adds labels to an issue, preserving existing ones.

Fetches the issue's current labels, merges with the provided IDs,
and updates the issue with the deduplicated combined set.

Usage: linear_add_labels "$issue_id" "$label_ids_json" "$options"
PUB_FUN
linear_add_labels() {
  __linear_add_labels__current_labels="$(linear_get_issue_labels "$1" "$3")" || return 1
  __linear_add_labels__current_ids="$(@pluck "$__linear_add_labels__current_labels" '.id')"
  __linear_add_labels__combined="$(@unique "$(@concat "$__linear_add_labels__current_ids" "$2")")"

  __linear_add_labels__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_add_labels__http_opts="$(__linear_api__http_opts "$__linear_add_labels__token")"
  __linear_add_labels__query="$(graphql_load "$__linear_api__SERVICE" "issue-update-labels")" || return 1
  __linear_add_labels__variables="$(@obj '.id' "$1" '.labelIds' "$__linear_add_labels__combined")"

  __linear_add_labels__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_add_labels__http_opts" \
      "$__linear_add_labels__query" \
      "$__linear_add_labels__variables"
  )" || return 1

  __linear_api__check_success "$__linear_add_labels__result" "issueUpdate"
}

:<<'PUB_FUN'
Transitions an issue to a new workflow state.

Usage: linear_update_issue_state "$issue_id" "$state_id" "$options"
PUB_FUN
linear_update_issue_state() {
  __linear_update_issue_state__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_update_issue_state__http_opts="$(__linear_api__http_opts "$__linear_update_issue_state__token")"
  __linear_update_issue_state__query="$(graphql_load "$__linear_api__SERVICE" "issue-update-state")" || return 1
  __linear_update_issue_state__variables="$(@obj '.id' "$1" '.stateId' "$2")"

  __linear_update_issue_state__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_update_issue_state__http_opts" \
      "$__linear_update_issue_state__query" \
      "$__linear_update_issue_state__variables"
  )" || return 1

  __linear_api__check_success "$__linear_update_issue_state__result" "issueUpdate"
}

:<<'PUB_FUN'
Finds the "Done" state ID for a team, given the teams JSON from
linear_list_teams and a team key (e.g. "OPS").

Returns the state ID, or fails if no completed state is found.

Usage: linear_find_done_state "$teams_json" "$team_key"
PUB_FUN
linear_find_done_state() {
  __linear_find_done_state__matched_teams="$(@filter "$1" ".key == \"$2\"")"
  __linear_find_done_state__team="$(@first "$__linear_find_done_state__matched_teams")"
  @defined "$__linear_find_done_state__team" || return 0

  __linear_find_done_state__states="$(@get "$__linear_find_done_state__team" '.states.nodes')"
  __linear_find_done_state__matched_states="$(@filter "$__linear_find_done_state__states" '.type == "completed" and .name == "Done"')"
  __linear_find_done_state__done_state="$(@first "$__linear_find_done_state__matched_states")"
  @get "$__linear_find_done_state__done_state" '.id'
}

:<<'PUB_FUN'
Moves an issue to a different team, setting it to the given workflow state.

The caller is responsible for looking up the target team's backlog state ID.

Usage: linear_move_issue_to_team "$issue_id" "$team_id" "$state_id" "$options"
PUB_FUN
linear_move_issue_to_team() {
  __linear_move_issue_to_team__token="$(__linear_api__validate_token "$4")" || return 1
  __linear_move_issue_to_team__http_opts="$(__linear_api__http_opts "$__linear_move_issue_to_team__token")"
  __linear_move_issue_to_team__query="$(graphql_load "$__linear_api__SERVICE" "issue-move-team")" || return 1
  __linear_move_issue_to_team__variables="$(@obj '.id' "$1" '.teamId' "$2" '.stateId' "$3")"

  __linear_move_issue_to_team__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_move_issue_to_team__http_opts" \
      "$__linear_move_issue_to_team__query" \
      "$__linear_move_issue_to_team__variables"
  )" || return 1

  __linear_api__check_success "$__linear_move_issue_to_team__result" "issueUpdate"
}

:<<'PUB_FUN'
Prints the one open issue titled exactly $1 on the team keyed $2, with its
id, identifier, url, title and createdAt; nothing when none is open. Open
means in any state but a completed or canceled one.

Usage: linear_find_open_issue_by_title "$title" "$team_key" "$options"
PUB_FUN
linear_find_open_issue_by_title() {
  __linear_find_open_issue_by_title__token="$(__linear_api__validate_token "$3")" || return 1
  __linear_find_open_issue_by_title__http_opts="$(__linear_api__http_opts "$__linear_find_open_issue_by_title__token")"
  __linear_find_open_issue_by_title__query="$(graphql_load "$__linear_api__SERVICE" "find-open-issue-by-title")" || return 1
  __linear_find_open_issue_by_title__variables="$(@obj '.title' "$1" '.teamKey' "$2")"

  __linear_find_open_issue_by_title__result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$__linear_find_open_issue_by_title__http_opts" \
      "$__linear_find_open_issue_by_title__query" \
      "$__linear_find_open_issue_by_title__variables"
  )" || return 1

  @first "$(@get "$__linear_find_open_issue_by_title__result" '.issues.nodes' "$(@arr)")"
}
