# lib/agents/incident.sh (module)

The incident procedure for a failure nothing else stops on: one Linear ticket
per streak, found by its title, opened by the first failure and, where the
caller asks for it, closed by the first success after it with the span it
covered. An automation that cannot start and a forge whose run comes back red
both go unwatched otherwise; the ticket is how each says so.

  agents_incident_open  OPS "Shepherd: cannot run" "$why" "$linear_options"
  agents_incident_close OPS "Shepherd: cannot run" "$linear_options"

## Public functions

### `agents_incident_find`

Prints the open issue titled $2 on the team keyed $1, nothing when there is
none.

### `agents_incident_open`

Opens the incident titled $2 on the team keyed $1 with the body $3, unless
one is already open, and prints the issue either way. A streak of failures
makes one ticket.

Usage: agents_incident_open <team_key> <title> <body> <linear_options>

### `agents_incident_close`

Closes the incident titled $2 on the team keyed $1 when one is open,
commenting the span it covered, and prints it; prints nothing when none is
open.

Usage: agents_incident_close <team_key> <title> <linear_options>

## Private functions

- `__agents__incident__span_note`
- `__agents__incident__team_id`
- `__agents__incident__done_state`

