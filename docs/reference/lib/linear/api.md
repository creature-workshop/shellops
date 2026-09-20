# lib/linear/api.sh (module)

Linear API client for issue queries, label management, and workflow operations.
Built on graphql/api.sh for query execution.

Operations are defined in lib/graphql/linear/*.graphql and loaded at
call time via graphql_load.

## Public functions

### `new_linear_options`

Creates default Linear options.

Usage: new_linear_options

### `new_attachment`

Creates a default attachment object for linear_add_attachment.

Usage:
  att="$(@set "$(new_attachment)" '.title' "repo" '.url' "https://...")"

### `linear_get_issue`

Fetches a Linear issue by its identifier (e.g. "SHSH-48").

Returns a JSON object with: identifier, url, title, description, priority,
priorityLabel, state, and labels.

Usage: linear_get_issue "$issue_id" "$options"

### `linear_get_issues`

Fetches each of IDENTIFIERS, as a struct array of issues.

An identifier Linear will not answer for is logged and left out rather than
failing the batch: one deleted or mistyped reference among ten should cost that
one reference. The array is therefore no longer than IDENTIFIERS.

Usage: linear_get_issues "$identifiers" "$options"

### `linear_list_teams`

Lists all teams in the workspace, including their workflow states.

Returns a JSON array of team objects with: id, name, key, states.

Usage: linear_list_teams "$options"

### `linear_list_untriaged_issues`

Lists untriaged issues scoped to the given team IDs. Paginated.

Excludes issues that are completed, cancelled, started, or already
carry a blizz/* label.

Returns a JSON array of issue objects.

Usage: linear_list_untriaged_issues "$options" "$team_ids_json"

### `linear_get_issue_labels`

Returns the current labels attached to an issue.

Returns a JSON array of {id, name} objects.

Usage: linear_get_issue_labels "$issue_id" "$options"

### `linear_list_labels`

Lists all workspace-level issue labels. Paginated.

Returns a JSON array of {id, name, color} objects.

Usage: linear_list_labels "$options"

### `linear_add_comment`

Creates a comment on a Linear issue.

Usage: linear_add_comment "$issue_id" "$body" "$options"

### `linear_create_issue`

Creates an issue on a Linear team and prints what was created
({id, identifier, url, title}).

Usage: linear_create_issue "$team_id" "$title" "$description" "$options"

### `linear_add_attachment`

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

### `linear_create_label`

Creates a workspace-level issue label.

Returns the created label object with id and name.

Usage: linear_create_label "$name" "$color" "$options"

### `linear_add_labels`

Adds labels to an issue, preserving existing ones.

Fetches the issue's current labels, merges with the provided IDs,
and updates the issue with the deduplicated combined set.

Usage: linear_add_labels "$issue_id" "$label_ids_json" "$options"

### `linear_update_issue_state`

Transitions an issue to a new workflow state.

Usage: linear_update_issue_state "$issue_id" "$state_id" "$options"

### `linear_find_done_state`

Finds the "Done" state ID for a team, given the teams JSON from
linear_list_teams and a team key (e.g. "OPS").

Returns the state ID, or fails if no completed state is found.

Usage: linear_find_done_state "$teams_json" "$team_key"

### `linear_move_issue_to_team`

Moves an issue to a different team, setting it to the given workflow state.

The caller is responsible for looking up the target team's backlog state ID.

Usage: linear_move_issue_to_team "$issue_id" "$team_id" "$state_id" "$options"

### `linear_find_open_issue_by_title`

Prints the one open issue titled exactly $1 on the team keyed $2, with its
id, identifier, url, title and createdAt; nothing when none is open. Open
means in any state but a completed or canceled one.

Usage: linear_find_open_issue_by_title "$title" "$team_key" "$options"

## Private functions

`__linear_api__validate_token`, `__linear_api__http_opts`, `__linear_api__check_success`, `__linear_api__collect_issue`

