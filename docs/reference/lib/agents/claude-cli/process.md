# lib/agents/claude-cli/process.sh (fragment)

What only the Claude Code CLI needs in order to be started: the session id an
agent is, what one run is told, and the headless command line it takes.

The CLI is started in the workspace rather than told where it is, so the run
sees the checkout as its working directory the way a person at a terminal
there would.

## Private functions

- `__agents__claude_cli__session_id`
- `__agents__claude_cli__open_session`
- `__agents__claude_cli__started`
- `__agents__claude_cli__new_start`
- `__agents__claude_cli__start`
- `__agents__claude_cli__argv`

