#!/bin/sh

:<<'DOC'
Cursor Cloud Agents API client for launching and polling headless agents.
Built on http_request from http/api.sh.

API reference: https://cursor.com/docs-static/cloud-agents-openapi.yaml
DOC

import "$SHELLOPS_DIR/lib/http/api.sh"

__cursor_api__BASE="https://api.cursor.com"
__cursor_api__AGENTS_ENDPOINT="/v0/agents"

__cursor_api__POLL_INTERVAL_SECS=10
__cursor_api__POLL_MAX_ATTEMPTS=120

:<<'DOC'
Creates default Cursor API options.

Usage: new_cursor_options
DOC
new_cursor_options() {
  @obj \
    '.api_key'    "" \
    '.repository' "" \
    '.ref'        "main" \
    '.model'      ""
}

__cursor_api__validate_key() {
  __cursor_api__validate_key__options="$1"

  __cursor_api__validate_key__key="$(@option "$__cursor_api__validate_key__options" 'api_key' '')"
  if [ -z "$__cursor_api__validate_key__key" ]; then
    error "No Cursor API key set"
    return 1
  fi

  echo "$__cursor_api__validate_key__key"
}

__cursor_api__agent_url() {
  echo "${__cursor_api__BASE}${__cursor_api__AGENTS_ENDPOINT}/$1"
}

__cursor_api__http_opts() {
  @set '{}' '.auth' "Bearer $1"
}

__cursor_api__launch_http_opts() {
  @set '{}' '.auth' "Bearer $1" '.max_time' 30 '.retries' 1
}

:<<'DOC'
Launches a cloud agent with the given prompt text.

When options.model is non-empty, sets the top-level "model" field on the
create request (explicit model id). When empty, the field is omitted and
Cursor resolves user/team/system defaults.

Returns the agent ID on success.

Usage: cursor_launch_agent "$options" "$prompt_text"
DOC
cursor_launch_agent() {
  __cursor_launch_agent__options="$1"
  __cursor_launch_agent__prompt_text="$2"

  __cursor_launch_agent__api_key="$(__cursor_api__validate_key "$__cursor_launch_agent__options")" || return 1
  __cursor_launch_agent__http_opts="$(__cursor_api__launch_http_opts "$__cursor_launch_agent__api_key")"
  __cursor_launch_agent__repository="$(@option "$__cursor_launch_agent__options" 'repository' '')"
  __cursor_launch_agent__ref="$(@option "$__cursor_launch_agent__options" 'ref' 'main')"
  __cursor_launch_agent__model="$(@option "$__cursor_launch_agent__options" 'model' '')"

  __cursor_launch_agent__body="$(@set '{}' \
    '.prompt.text'          "$__cursor_launch_agent__prompt_text" \
    '.source.repository'    "$__cursor_launch_agent__repository" \
    '.source.ref'           "$__cursor_launch_agent__ref" \
    '.target.autoCreatePr'  false)"

  if [ -n "$__cursor_launch_agent__model" ]; then
    __cursor_launch_agent__body="$(@set "$__cursor_launch_agent__body" '.model' "$__cursor_launch_agent__model")"
  fi

  __cursor_launch_agent__result="$(
    http_post \
      "${__cursor_api__BASE}${__cursor_api__AGENTS_ENDPOINT}" \
      "$__cursor_launch_agent__body" \
      "$__cursor_launch_agent__http_opts"
  )" || return 1

  @get "$__cursor_launch_agent__result" '.id'
}

:<<'DOC'
Lists model IDs recommended for agent launch requests (GET /v0/models).

Returns a JSON string array of model id strings.

Usage: cursor_list_models "$options"
DOC
cursor_list_models() {
  __cursor_list_models__options="$1"

  __cursor_list_models__api_key="$(__cursor_api__validate_key "$__cursor_list_models__options")" || return 1
  __cursor_list_models__http_opts="$(__cursor_api__http_opts "$__cursor_list_models__api_key")"

  __cursor_list_models__result="$(
    http_get \
      "${__cursor_api__BASE}/v0/models" \
      "$__cursor_list_models__http_opts"
  )" || return 1

  @get "$__cursor_list_models__result" '.models'
}

:<<'DOC'
Polls a cloud agent until it reaches a terminal status.

Terminal statuses: FINISHED, ERROR, EXPIRED.
Returns the final status string.

Usage: cursor_poll_agent "$options" "$agent_id"
DOC
cursor_poll_agent() {
  __cursor_poll_agent__options="$1"
  __cursor_poll_agent__agent_id="$2"

  __cursor_poll_agent__api_key="$(__cursor_api__validate_key "$__cursor_poll_agent__options")" || return 1
  __cursor_poll_agent__http_opts="$(__cursor_api__http_opts "$__cursor_poll_agent__api_key")"
  __cursor_poll_agent__url="$(__cursor_api__agent_url "$__cursor_poll_agent__agent_id")"

  __cursor_poll_agent__attempt=1
  while [ "$__cursor_poll_agent__attempt" -le "$__cursor_api__POLL_MAX_ATTEMPTS" ]; do
    __cursor_poll_agent__result="$(http_get "$__cursor_poll_agent__url" "$__cursor_poll_agent__http_opts")" || return 1
    __cursor_poll_agent__status="$(@get "$__cursor_poll_agent__result" '.status')"

    case "$__cursor_poll_agent__status" in
      FINISHED|ERROR|EXPIRED)
        echo "$__cursor_poll_agent__status"
        return 0
        ;;
      RUNNING|CREATING)
        log "Agent $__cursor_poll_agent__agent_id: $__cursor_poll_agent__status (poll $__cursor_poll_agent__attempt/$__cursor_api__POLL_MAX_ATTEMPTS)"
        sleep "$__cursor_api__POLL_INTERVAL_SECS"
        ;;
      *)
        error "Agent $__cursor_poll_agent__agent_id: unexpected status '$__cursor_poll_agent__status'"
        return 1
        ;;
    esac
    __cursor_poll_agent__attempt=$(( __cursor_poll_agent__attempt + 1 ))
  done

  error "Agent $__cursor_poll_agent__agent_id: timed out after $__cursor_api__POLL_MAX_ATTEMPTS polls"
  return 1
}

:<<'DOC'
Retrieves the agent's conversation and extracts the last assistant
message's text content.

Usage: cursor_get_result "$options" "$agent_id"
DOC
cursor_get_result() {
  __cursor_get_result__options="$1"
  __cursor_get_result__agent_id="$2"

  __cursor_get_result__api_key="$(__cursor_api__validate_key "$__cursor_get_result__options")" || return 1
  __cursor_get_result__http_opts="$(__cursor_api__http_opts "$__cursor_get_result__api_key")"
  __cursor_get_result__url="$(__cursor_api__agent_url "$__cursor_get_result__agent_id")/conversation"

  __cursor_get_result__result="$(http_get "$__cursor_get_result__url" "$__cursor_get_result__http_opts")" || return 1
  __cursor_get_result__messages="$(@get "$__cursor_get_result__result" '.messages')"

  __cursor_get_result__assistant_messages="$(@filter "$__cursor_get_result__messages" '.type == "assistant_message"')"
  __cursor_get_result__last_message="$(@last "$__cursor_get_result__assistant_messages")"
  @get "$__cursor_get_result__last_message" '.text'
}

:<<'DOC'
Sends a followup prompt to an existing agent and polls until it finishes.

Returns the agent's latest assistant message text on success.

Usage: cursor_followup_agent "$options" "$agent_id" "$followup_text"
DOC
cursor_followup_agent() {
  __cursor_followup_agent__options="$1"
  __cursor_followup_agent__agent_id="$2"
  __cursor_followup_agent__followup_text="$3"

  __cursor_followup_agent__api_key="$(__cursor_api__validate_key "$__cursor_followup_agent__options")" || return 1
  __cursor_followup_agent__http_opts="$(__cursor_api__http_opts "$__cursor_followup_agent__api_key")"
  __cursor_followup_agent__url="$(__cursor_api__agent_url "$__cursor_followup_agent__agent_id")/followup"
  __cursor_followup_agent__body="$(@set '{}' '.prompt.text' "$__cursor_followup_agent__followup_text")"

  http_post "$__cursor_followup_agent__url" "$__cursor_followup_agent__body" "$__cursor_followup_agent__http_opts" > /dev/null || return 1
  log "Followup sent to agent $__cursor_followup_agent__agent_id"

  __cursor_followup_agent__status="$(cursor_poll_agent "$__cursor_followup_agent__options" "$__cursor_followup_agent__agent_id")" || return 1
  if [ "$__cursor_followup_agent__status" != "FINISHED" ]; then
    error "Agent $__cursor_followup_agent__agent_id followup ended with status: $__cursor_followup_agent__status"
    return 1
  fi

  cursor_get_result "$__cursor_followup_agent__options" "$__cursor_followup_agent__agent_id"
}

:<<'DOC'
Deletes a cloud agent (HTTP DELETE on the agent resource). Permanent and
cannot be undone.

The [Cursor Cloud Agents OpenAPI](https://cursor.com/docs-static/cloud-agents-openapi.yaml)
documents this as deleting the agent resource; in practice the provider
stops server-side work tied to that id, so calling this while status is
still RUNNING/CREATING is the right way to tear down an agent when a CI job
is cancelled—e.g. `trap 'cursor_cleanup_agent "$opts" "$agent_id"' EXIT`
after launch, or a dedicated cleanup step that reads the last agent id from
job state.

Use after you have fetched the result you need (e.g. FINISHED) or when
discarding a failed run so the agent does not linger in the Cursor
dashboard. For CI and headless pipelines this is the appropriate cleanup
once polling ends; do not DELETE an agent you still need to poll or read
conversation from.

Usage: cursor_cleanup_agent "$options" "$agent_id"
DOC
cursor_cleanup_agent() {
  __cursor_cleanup_agent__options="$1"
  __cursor_cleanup_agent__agent_id="$2"

  __cursor_cleanup_agent__api_key="$(__cursor_api__validate_key "$__cursor_cleanup_agent__options")" || return 1
  __cursor_cleanup_agent__http_opts="$(__cursor_api__http_opts "$__cursor_cleanup_agent__api_key")"
  __cursor_cleanup_agent__url="$(__cursor_api__agent_url "$__cursor_cleanup_agent__agent_id")"

  http_delete "$__cursor_cleanup_agent__url" "$__cursor_cleanup_agent__http_opts" > /dev/null
}
