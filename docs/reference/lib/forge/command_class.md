# lib/forge/command_class.sh (fragment)

Classifying the forge operations a shell command performs.

Usage:
  import "$SHELLOPS_DIR/lib/forge/command_class.sh"

  forge__command_merges_review_branch "$command"

## Public functions

### `forge__command_merges_review_branch`

Prints true when the command merges a review branch through a forge CLI,
false otherwise.

Usage: forge__command_merges_review_branch "$command"

## Private functions

- `__forge__command_class__signatures`

