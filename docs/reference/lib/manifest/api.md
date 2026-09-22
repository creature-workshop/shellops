# lib/manifest/api.sh (module)

API for getting and setting info in the project manifest.

Schema entries are either jq paths (start with . or [) or function names.
Function-valued entries are called to compute the value on first access.

## Public functions

### `manifest__present`

Prints true when the project carries a manifest.json to read, false when it
does not. A reader that has a default for a silent manifest asks this before
reading, since a missing file and an unreadable one are otherwise the same
failure.

Usage: if @is_true "$(manifest__present)"; then ... fi

### `manifest__get`

  Gets a particular key from the kaitos manifest.

  Usage: manifest__get <key>

### `manifest__set`

  Sets a particular key in the kaitos manifest.

  Usage: manifest__set <key> <value>

## Private functions

- `__manifest__api_schema_path`
- `__manifest__get__read_jq_path`
- `__manifest__get__read_function`

## Constants and variables

### `__manifest__API_CACHE` (private constant)

Memoization keyed by logical schema key. A single struct object stands in for
the bash associative array we can't use in POSIX sh; cached values are always
defined (the read path only caches after the null/missing guard), so a missing
key is indistinguishable from an uncached one.

