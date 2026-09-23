# lib/areas/at_ref.sh (module)

The testing config as it stood at an earlier commit, read from git rather than
the working tree, so a caller can compare the mapping a review started from
with the one it arrives at.

## Public functions

### `areas__config_at_ref`

Prints the testing config at <ref>: the same file the working tree resolves the
config from (areas__config_path), read at that commit. Prints null when the
working tree resolves no config, when the file is absent or unreadable at the
ref, when it does not parse, or when the config lived elsewhere at that commit
(an inline manifest block that has since moved to a testmap, or the reverse).

  areas__config_at_ref abc123  ->  {"areas": {...}, "suites": {...}}

args:
  $1  The commit to read at

Usage: areas__config_at_ref "$ref"

| Argument | Meaning |
| --- | --- |
| `$1` | The commit to read at |

## Private functions

- `__areas__at_ref__inline`

