# lib/agents/claude-cli/options.sh (fragment)

The claude-cli block of the run options: the context every headless call takes
it under, and the defaults a run starts from. Every other file of this adaptor
reads the block through these two rather than reaching into the options by
path, so what a key is called and what it does when nobody names it are written
down once.

## Private functions

- `__agents__claude_cli__new_options`

