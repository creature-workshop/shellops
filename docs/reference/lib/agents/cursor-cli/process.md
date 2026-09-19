# lib/agents/cursor-cli/process.sh (fragment)

What only the Cursor CLI needs: the context the headless base runs it under,
the chat an agent is, the headless command line a run takes, and the models
the account has.

The Cursor CLI is told which directory to work in rather than being started
in it, so a run's own working directory is the one the caller already had.

## Private functions

`__cursor_cli__option`, `__cursor_cli__command`, `__cursor_cli__create_chat`, `__cursor_cli__created_chat_id`, `__cursor_cli__first_line`, `__cursor_cli__end`, `__cursor_cli__start`, `__cursor_cli__argv`, `__cursor_cli__with_force`, `__cursor_cli__models`

