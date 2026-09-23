# lib/os/api.sh (module)

Operating-system path helpers: what exists on disk, and where.

## Public functions

### `os__existing_dir`

Prints the nearest existing directory at or above <path>, so a path that is not
on disk yet resolves to a real ancestor a command can run in. An existing
directory prints as itself, a path with no existing ancestor short of the root
prints /, and an empty path prints nothing.

  os__existing_dir /repo/new/deeper/file.txt   # -> /repo, when only /repo exists

Usage: os__existing_dir <path>

## Private functions


