# lib/toml/api.sh (module)

Section-aware TOML read/write primitives.

Not a full TOML parser — handles the flat key-value patterns common in
Cargo.toml and similar configuration files. Operates on files directly
with atomic temp-file-then-mv writes.

## Public functions

### `toml__get`

Reads a value from a [section] by key name.
Returns the raw value (unquoted for strings, as-is for booleans/numbers).
Returns empty string if not found.

  toml__get "Cargo.toml" "package" "version"
  toml__get "Cargo.toml" "workspace.package" "edition"

### `toml__set`

Sets a key in a section. Updates if exists, appends before the next section
header if not. Creates the section if it doesn't exist.

  toml__set "Cargo.toml" "package" "version" '"1.2.3"'

### `toml__has_key`

Returns 0 if key exists in section, 1 otherwise.

  toml__has_key "Cargo.toml" "package" "version"

### `toml__replace`

Targeted replacement of a specific value for a key within a section.
Only replaces if the current value matches $old.

  toml__replace "Cargo.toml" "workspace.package" "version" "1.0.0" "2.0.0"

### `toml__inline_set`

Sets a field within a TOML inline table on a single line.
If the field exists, replaces its value. If not, inserts before the closing brace.
Returns the modified line on stdout.

  toml__inline_set 'foo = { path = "bar", version = "=1.0" }' "version" '"=2.0"'
  toml__inline_set 'foo = { path = "bar" }' "version" '"=2.0"'

### `toml__inline_remove`

Removes a field from a TOML inline table on a single line.
Handles leading comma (`, field = "val"`) and trailing comma (`field = "val", `).
No-op if the field is not present. Returns the modified line on stdout.

  toml__inline_remove 'foo = { path = "bar", registry = "internal" }' "registry"
  # → 'foo = { path = "bar" }'

## Private functions

- `__toml__is_header`
- `__toml__key_matches`
- `__toml__str_contains`
- `__toml__inline_has_field`
- `__toml__unquote_value`
- `__toml__line_value`
- `__toml__str_replace_all__step`
- `__toml__str_replace_all`
- `__toml__resolve_dotted__as_nested_key`
- `__toml__resolve_dotted`
- `__toml__append__on_leave_section`
- `__toml__append_to_section`
- `__toml__update_key_in_file`
- `__toml__replace_value_in_file`
- `__toml__get__scan_file`
- `__toml__has_key__scan_file`
- `__toml__inline_set__replace_field`
- `__toml__inline_set__insert_field`
- `__toml__inline_remove__strip_field`

