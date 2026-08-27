#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Classifying the forge operations a shell command performs.

Usage:
  import "$SHELLOPS_DIR/lib/forge/command_class.sh"

  forge_command_merges_pr "$command"
DOC

:<<'DOC'
Prints true when the command merges a pull/merge request from a forge CLI
(glab mr merge, gh pr merge), false otherwise.

Usage: forge_command_merges_pr "$command"
DOC
forge_command_merges_pr() {
  # The shell-aware lexer is shared with lib/git's classifiers so every
  # classifier reads commands the same way.
  printf '%s\n' "$1" \
    | @succeeds awk \
      -f "$SHELLOPS_DIR/lib/git/shell_lex.awk" \
      -f "$SHELLOPS_DIR/lib/forge/merges_pr.awk"
}
