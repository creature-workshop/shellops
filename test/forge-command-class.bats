#!/usr/bin/env bats
# Covers the lib/forge command classifier — the review-branch merge predicate
# over the shared shell-aware lexer — and the adaptor members of the
# review-merge-command contract that feed it.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/forge/command_class.sh"
}

@test "forge__command_merges_review_branch: reads glab mr merge as true" {
  run forge__command_merges_review_branch 'glab mr merge 7'
  [ "$output" = "true" ]
}

@test "forge__command_merges_review_branch: reads gh pr merge as true" {
  run forge__command_merges_review_branch 'gh pr merge 7 --squash'
  [ "$output" = "true" ]
}

@test "forge__command_merges_review_branch: finds the merge inside a command chain" {
  run forge__command_merges_review_branch 'cd /x && gh pr merge 7'
  [ "$output" = "true" ]
}

@test "forge__command_merges_review_branch: reads an unrelated command as false" {
  run forge__command_merges_review_branch 'git status'
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: a merge-like word alone is false" {
  run forge__command_merges_review_branch 'echo mergers'
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: command-shaped text in a quoted argument is false" {
  run forge__command_merges_review_branch "printf '%s' 'gh pr merge 7'"
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: merge-shaped text as data to another command is false" {
  run forge__command_merges_review_branch 'echo gh pr merge 7'
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: heredoc bodies never classify" {
  cmd="$(printf "cat <<'EOF'\n(glab mr merge, gh pr merge)\nEOF\n")"
  run forge__command_merges_review_branch "$cmd"
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: an insights invocation carrying merge terms is false" {
  run forge__command_merges_review_branch "insights search 'gitlab merge request approval gh pr merge'"
  [ "$output" = "false" ]
}

@test "forge__command_merges_review_branch: finds the merge inside a quoted substitution" {
  # The command under test is data: the substitution is meant to reach the
  # classifier unexpanded.
  # shellcheck disable=SC2016
  run forge__command_merges_review_branch 'echo "$(gh pr merge 7 2>&1)"'
  [ "$output" = "true" ]
}

@test "gitlab adaptor: names its review-merge command" {
  run gitlab__review_merge_command
  [ "$output" = "glab mr merge" ]
}

@test "github adaptor: names its review-merge command" {
  run github__review_merge_command
  [ "$output" = "gh pr merge" ]
}

@test "forgejo adaptor: no review-merge command, and that is not a failure" {
  run forgejo__review_merge_command
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
