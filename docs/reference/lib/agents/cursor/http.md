# lib/agents/cursor/http.sh (fragment)

The HTTP side of the cursor adaptor: the key the run options carry, the
request options for a read and for a write that must not be retried into a
duplicate, and the URLs of the v1 Cloud Agents API.

The cursor adaptor: Cursor Cloud Agents, v1. An agent is durable and every
prompt is a run on it; a run's status, final reply and pushed branches are
read from the run. A run routes to Cursor's own machines, or to a pool or
machine the caller hosts, through the options' cursor.env block, which
options.schema.json beside this file defines.

Authored as the @agent.cursor structural contract at the bottom of this
file: the interpreter re-homes each inner role to cursor_<role>, which
lib/agents/api.sh dispatches to as agents_<role>, and which any caller may
import and call by name (ADR 000005). Implements the contract
lib/agents/base.sh names. Built on lib/http.

API reference: https://cursor.com/docs-static/cloud-agents-openapi.yaml

## Private functions

- `__agents__cursor__http__agents_url`
- `__agents__cursor__http__models_url`
- `__agents__cursor__http__key`
- `__agents__cursor__http__read_opts`
- `__agents__cursor__http__write_opts`
- `__agents__cursor__http__agent_url`
- `__agents__cursor__http__run_url`

## Constants and variables

### `__agents__cursor__http__BASE` (private constant)

The API's origin; CURSOR_API_BASE points a run at another host.

### `__agents__cursor__http__AGENTS` (private constant)

The path of the agents collection under the origin.

### `__agents__cursor__http__MODELS` (private constant)

The path of the models listing under the origin.

