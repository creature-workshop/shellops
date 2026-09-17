# The headless command line one Claude Code CLI run takes, as an array of
# arguments: the CLI, the flags that make it answer without a terminal, what the
# options add, the session the run belongs to, and the prompt last.
#
# Input: the run options.
# Args: --argjson defaults <the claude-cli block __claude_cli__new_options
#                           prints, which the options' own block overrides>
#       --argjson start    {agent, run, prompt, key, session_flag}
#
# An option left empty is one nobody named, so its flag is left off and the CLI
# keeps its own answer.

def text($value): if $value == null then "" else ($value | tostring) end;

($ARGS.named.defaults + (.["claude-cli"] // {})) as $block
| $ARGS.named.start as $start
| text(.model) as $model
| text($block.mcp_config) as $mcp_config
| text($block.effort) as $effort
| text($block.max_budget_usd) as $budget
| ($block.allowed_tools // []) as $allowed_tools
| [ $block.command, "-p", "--output-format", "text", "--permission-mode", $block.permission_mode ]
  + (if $block.bare then ["--bare"] else [] end)
  + (if $mcp_config != "" then ["--strict-mcp-config", "--mcp-config", $mcp_config] else [] end)
  + (if ($allowed_tools | length) > 0 then ["--allowedTools", ($allowed_tools | join(" "))] else [] end)
  + (if $model != "" then ["--model", $model] else [] end)
  + (if $effort != "" then ["--effort", $effort] else [] end)
  + (if $budget != "" then ["--max-budget-usd", $budget] else [] end)
  + [ $start.session_flag, $start.agent, $start.prompt ]
