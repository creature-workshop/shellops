#!/usr/bin/env bats
# Covers the lib/forge command classifier: the forge-CLI PR-merge predicate
# over the shared shell-aware lexer.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/forge/command_class.sh"
}

@test "forge_command_merges_pr: reads glab mr merge as true" {
  run forge_command_merges_pr 'glab mr merge 7'
  [ "$output" = "true" ]
}

@test "forge_command_merges_pr: reads gh pr merge as true" {
  run forge_command_merges_pr 'gh pr merge 7 --squash'
  [ "$output" = "true" ]
}

@test "forge_command_merges_pr: finds the merge inside a command chain" {
  run forge_command_merges_pr 'cd /x && gh pr merge 7'
  [ "$output" = "true" ]
}

@test "forge_command_merges_pr: reads an unrelated command as false" {
  run forge_command_merges_pr 'git status'
  [ "$output" = "false" ]
}

@test "forge_command_merges_pr: a merge-like word alone is false" {
  run forge_command_merges_pr 'echo mergers'
  [ "$output" = "false" ]
}

@test "forge_command_merges_pr: command-shaped text in a quoted argument is false" {
  run forge_command_merges_pr "printf '%s' 'gh pr merge 7'"
  [ "$output" = "false" ]
}

@test "forge_command_merges_pr: merge-shaped text as data to another command is false" {
  run forge_command_merges_pr 'echo gh pr merge 7'
  [ "$output" = "false" ]
}

@test "forge_command_merges_pr: heredoc bodies never classify" {
  cmd="$(printf "cat <<'EOF'\n(glab mr merge, gh pr merge)\nEOF\n")"
  run forge_command_merges_pr "$cmd"
  [ "$output" = "false" ]
}

@test "forge_command_merges_pr: an insights invocation carrying merge terms is false" {
  run forge_command_merges_pr "insights search 'gitlab merge request approval gh pr merge'"
  [ "$output" = "false" ]
}
