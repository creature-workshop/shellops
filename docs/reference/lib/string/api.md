# lib/string/api.sh

*Undocumented.*

## Public functions

### `string_contains`

Returns 0 if text contains the given substring, 1 otherwise.

Usage: string_contains "$text" "$substring"

### `string_starts_with`

Returns 0 if text starts with the given prefix, 1 otherwise.

Usage: string_starts_with "$text" "$prefix"

### `string_ends_with`

Returns 0 if text ends with the given suffix, 1 otherwise.

Usage: string_ends_with "$text" "$suffix"

### `string_trim_newlines`

Prints TEXT with trailing newlines removed.

Usage: string_trim_newlines "$text"

### `string_replace`

Replaces every occurrence of a literal marker with a plain string.
Markers are exact substrings, not patterns.

Usage: string_replace "$text" "$marker" "$replacement"

### `string_replace_json`

Replaces every occurrence of a literal marker with a JSON value. JSON strings
are inserted as raw text; structured values (objects, arrays, numbers, booleans,
null) are serialized to compact JSON first.

Usage: string_replace_json "$text" "$marker" "$value_json"

### `string_replace_file`

Reads a file and applies one marker substitution (same rules as
string_replace_json). Writes the result to stdout.

Usage: string_replace_file "$path" "$marker" "$value_json"

## Private functions

- `__string__replace_all`

