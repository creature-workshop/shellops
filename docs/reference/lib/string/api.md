# lib/string/api.sh

*Undocumented.*

## Public functions

### `string__contains`

Returns 0 if text contains the given substring, 1 otherwise.

Usage: string__contains "$text" "$substring"

### `string__starts_with`

Returns 0 if text starts with the given prefix, 1 otherwise.

Usage: string__starts_with "$text" "$prefix"

### `string__ends_with`

Returns 0 if text ends with the given suffix, 1 otherwise.

Usage: string__ends_with "$text" "$suffix"

### `string__trim_newlines`

Prints TEXT with trailing newlines removed.

Usage: string__trim_newlines "$text"

### `string__replace`

Replaces every occurrence of a literal marker with a plain string.
Markers are exact substrings, not patterns.

Usage: string__replace "$text" "$marker" "$replacement"

### `string__replace_json`

Replaces every occurrence of a literal marker with a JSON value. JSON strings
are inserted as raw text; structured values (objects, arrays, numbers, booleans,
null) are serialized to compact JSON first.

Usage: string__replace_json "$text" "$marker" "$value_json"

### `string__replace_file`

Reads a file and applies one marker substitution (same rules as
string__replace_json). Writes the result to stdout.

Usage: string__replace_file "$path" "$marker" "$value_json"

## Private functions

- `__string__replace_all`

