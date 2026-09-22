# lib/agents/cursor-cli/process.sh (fragment)

What only the Cursor CLI needs: the context the headless base runs it under,
the chat an agent is, the headless command line a run takes, and the models
the account has.

The Cursor CLI is told which directory to work in rather than being started
in it, so a run's own working directory is the one the caller already had.

## Private functions

- `__agents__cursor_cli__option`
- `__agents__cursor_cli__command`
- `__agents__cursor_cli__create_chat`
- `__agents__cursor_cli__created_chat_id`
- `__agents__cursor_cli__first_line`
- `__agents__cursor_cli__end`
- `__agents__cursor_cli__start`
- `__agents__cursor_cli__argv`
- `__agents__cursor_cli__with_force`
- `__agents__cursor_cli__models`

