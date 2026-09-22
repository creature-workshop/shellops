# lib/shell_rc/api.sh (module)

API for managing persistent shell rc files.

Provides helpers to detect the user's shell rc file, check for existing
lines, append new lines (with or without interactive confirmation).

## Public functions

### `shell_rc__offer_line`

Offer to append a line to the user's shell rc file.

In interactive shells, prompts for confirmation. In non-interactive shells
or unsupported shells, prints a warning with the line to add manually.
Idempotent: skips if the line already exists.

### `shell_rc__add_line`

Append a line to the user's shell rc file without prompting.

Use this when intent has already been declared (e.g. via ops.lock postinstall)
and interactive confirmation would be redundant.
Idempotent: skips if the line already exists.

## Private functions

- `__shell_rc__path`
- `__shell_rc__has_line`
- `__shell_rc__is_interactive`
- `__shell_rc__append_line_to_file`

