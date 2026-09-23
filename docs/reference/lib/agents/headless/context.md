# lib/agents/headless/context.sh (fragment)

What one headless adaptor tells the base about itself, so the base can do
the rest for any of them.

## Public functions

### `agents__headless__context`

Prints the context every other headless call takes: the adaptor's id $1, the
environment variable $2 that carries its key into the CLI, and the options
schema beside the adaptor's plugin, which the id names.

  agents__headless__context claude-cli ANTHROPIC_API_KEY
  ->  {"id":"claude-cli","token_env":"ANTHROPIC_API_KEY","schema":"<lib>/agents/claude-cli/options.schema.json"}

## Private functions


