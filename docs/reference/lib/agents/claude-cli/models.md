# lib/agents/claude-cli/models.sh (fragment)

The models a claude-cli run may name, asked of Anthropic. The Claude Code CLI
has no command that says what an account may use, so the adaptor asks the
account's own provider instead of carrying a list beside the plugin, which
would be wrong on the day a model ships and wrong again on the day one
retires.

The key travels in the header Anthropic reads it from, and the version of the
API this speaks travels beside it, because Anthropic dates its API rather than
putting the version in the path. The key is read out of the run options the way
every other role reads it, through the context options.sh names, which the
adaptor's plugin imports beside this file.

API reference: https://docs.anthropic.com/en/api/models-list

## Private functions

- `__agents__claude_cli__models__url`
- `__agents__claude_cli__models__request_opts`
- `__agents__claude_cli__models__list`

