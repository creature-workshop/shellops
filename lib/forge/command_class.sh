#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"
import "$SHELLOPS_DIR/lib/gitlab/review_merge_command.sh"
import "$SHELLOPS_DIR/lib/github/review_merge_command.sh"
import "$SHELLOPS_DIR/lib/forgejo/review_merge_command.sh"

:<<'FRAGMENT'
Classifying the forge operations a shell command performs.

Usage:
  import "$SHELLOPS_DIR/lib/forge/command_class.sh"

  forge_command_merges_review_branch "$command"
FRAGMENT

:<<'FUN'
Prints the review-merge command of every adaptor as a struct array of command
strings; a forge with no such CLI contributes no entry.
FUN
__forge_command_class__signatures() {
  __forge_command_class__signatures__list="$(@arr)"
  for __forge_command_class__signatures__member in \
    gitlab_review_merge_command \
    github_review_merge_command \
    forgejo_review_merge_command
  do
    __forge_command_class__signatures__one="$("$__forge_command_class__signatures__member")"
    if @defined "$__forge_command_class__signatures__one"; then  # private-name-check: allow -- the name predates its module path
      __forge_command_class__signatures__one="$(@wrap "$__forge_command_class__signatures__one")"
      __forge_command_class__signatures__list="$(@push "$__forge_command_class__signatures__list" "$__forge_command_class__signatures__one")"
    fi
  done
  printf '%s\n' "$__forge_command_class__signatures__list"
}

:<<'PUB_FUN'
Prints true when the command merges a review branch through a forge CLI,
false otherwise.

Usage: forge_command_merges_review_branch "$command"
PUB_FUN
forge_command_merges_review_branch() {
  # The shell-aware lexer is shared with lib/git's classifiers so every
  # classifier reads commands the same way.
  __forge_command_merges_review_branch__list="$(__forge_command_class__signatures)"
  __forge_command_merges_review_branch__signatures="$(@join "$__forge_command_merges_review_branch__list" ";")"
  printf '%s\n' "$1" \
    | @succeeds awk \
      -v "signatures=$__forge_command_merges_review_branch__signatures" \
      -f "$SHELLOPS_DIR/lib/git/shell_lex.awk" \
      -f "$SHELLOPS_DIR/lib/forge/merges_review_branch.awk"
}
