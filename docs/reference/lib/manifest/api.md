# lib/manifest/api.sh (module)

API for getting and setting info in the project manifest.

Schema entries are either jq paths (start with . or [) or function names.
Function-valued entries are called to compute the value on first access.

## Public functions

### `manifest_present`

Prints true when the project carries a manifest.json to read, false when it
does not. A reader that has a default for a silent manifest asks this before
reading, since a missing file and an unreadable one are otherwise the same
failure.

Usage: if @is_true "$(manifest_present)"; then ... fi

### `manifest_get`

  Gets a particular key from the kaitos manifest.

  Usage: manifest_get <key>

### `manifest_set`

  Sets a particular key in the kaitos manifest.

  Usage: manifest_set <key> <value>

## Private functions

`__manifest_api_schema_path`, `__manifest_get__read_jq_path`, `__manifest_get__read_function`

