#!/bin/sh

: <<'MODULE'
Section-aware TOML read/write primitives.

Not a full TOML parser — handles the flat key-value patterns common in
Cargo.toml and similar configuration files. Operates on files directly
with atomic temp-file-then-mv writes.
MODULE

__toml__is_header() {
  case "$1" in
    "["*) return 0 ;;
    *) return 1 ;;
  esac
}

__toml__key_matches() {
  printf '%s\n' "$1" | grep -q "^[[:space:]]*${2}[[:space:]]*="
}

__toml__str_contains() {
  case "$1" in
    *"$2"*) return 0 ;;
    *)      return 1 ;;
  esac
}

: <<'FUN'
True when the inline table in $1 assigns a field named $2. A field whose own
name merely contains $2 does not answer for it, so "subversion" is not a match
for "version".
FUN
__toml__inline_has_field() {
  printf '%s\n' "$1" | grep -q "[{,][[:space:]]*${2}[[:space:]]*="
}

__toml__unquote_value() {
  __toml__unquote_value__raw="$1"
  __toml__unquote_value__raw="${__toml__unquote_value__raw#\"}"
  __toml__unquote_value__raw="${__toml__unquote_value__raw%\"}"
  printf '%s' "$__toml__unquote_value__raw"
}

: <<'FUN'
Prints the value a TOML key line assigns, still quoted, with the whitespace
around it trimmed. TOML leaves the spacing around the `=` up to the author, so
a line separates its key and value however it likes.

  __toml__line_value 'version   = "1.2.3"'  ->  "1.2.3"
FUN
__toml__line_value() {
  printf '%s' "${1#*=}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

__toml__str_replace_all__step() {
  __toml__str_replace_all__result="${__toml__str_replace_all__result}${__toml__str_replace_all__text%%"$__toml__str_replace_all__old"*}${__toml__str_replace_all__new}"
  __toml__str_replace_all__text="${__toml__str_replace_all__text#*"$__toml__str_replace_all__old"}"
}

__toml__str_replace_all() {
  __toml__str_replace_all__text="$1"
  __toml__str_replace_all__old="$2"
  __toml__str_replace_all__new="$3"
  __toml__str_replace_all__result=""

  while __toml__str_contains "$__toml__str_replace_all__text" "$__toml__str_replace_all__old"; do
    __toml__str_replace_all__step
  done

  printf '%s' "${__toml__str_replace_all__result}${__toml__str_replace_all__text}"
}

: <<'FUN'
Resolves dotted section notation into the actual section header and key
name present in the file. TOML allows "workspace.package" to appear as
either an explicit [workspace.package] header or as dotted keys under
[workspace] (e.g. package.version = "...").

If the section contains a dot and no matching [section] header exists,
splits on the last dot: parent becomes the section, child.key becomes the
effective key. Output: "section key" (space-separated).
FUN
__toml__resolve_dotted__as_nested_key() {
  __toml__resolve_dotted__parent="${__toml__resolve_dotted__section%.*}"
  __toml__resolve_dotted__child="${__toml__resolve_dotted__section##*.}"
  echo "${__toml__resolve_dotted__parent}" "${__toml__resolve_dotted__child}.${__toml__resolve_dotted__key}"
}

__toml__resolve_dotted() {
  __toml__resolve_dotted__file="$1"
  __toml__resolve_dotted__section="$2"
  __toml__resolve_dotted__key="$3"

  if __toml__str_contains "$__toml__resolve_dotted__section" "." \
    && ! grep -q "^\[${__toml__resolve_dotted__section}\]$" "$__toml__resolve_dotted__file" 2>/dev/null; then
    __toml__resolve_dotted__as_nested_key
    return
  fi

  echo "${__toml__resolve_dotted__section}" "${__toml__resolve_dotted__key}"
}

__toml__append__on_leave_section() {
  if ! $__toml__append__appended; then
    echo "${__toml__append__key} = ${__toml__append__value}"
    __toml__append__appended=true
  fi
  __toml__append__in_section=false
}

__toml__append_to_section() {
  __toml__append__file="$1"
  __toml__append__section="$2"
  __toml__append__key="$3"
  __toml__append__value="$4"
  __toml__append__temp_file="${__toml__append__file}.tmp"
  __toml__append__in_section=false
  __toml__append__appended=false

  while IFS= read -r __toml__append__line; do
    if [ "$__toml__append__line" = "[${__toml__append__section}]" ]; then
      __toml__append__in_section=true
      echo "$__toml__append__line"
      continue
    elif $__toml__append__in_section && __toml__is_header "$__toml__append__line"; then
      __toml__append__on_leave_section
    fi
    echo "$__toml__append__line"
  done < "$__toml__append__file" > "$__toml__append__temp_file"

  if $__toml__append__in_section && ! $__toml__append__appended; then
    echo "${__toml__append__key} = ${__toml__append__value}" >> "$__toml__append__temp_file"
  fi

  if ! $__toml__append__appended && ! $__toml__append__in_section; then
    printf '\n[%s]\n%s = %s\n' "$__toml__append__section" "$__toml__append__key" "$__toml__append__value" >> "$__toml__append__temp_file"
  fi

  mv "$__toml__append__temp_file" "$__toml__append__file"
}

__toml__update_key_in_file() {
  __toml__update__file="$1"
  __toml__update__section="$2"
  __toml__update__key="$3"
  __toml__update__value="$4"
  __toml__update__temp_file="${__toml__update__file}.tmp"
  __toml__update__in_section=false
  __toml__update__replaced=false

  while IFS= read -r __toml__update__line; do
    if [ "$__toml__update__line" = "[${__toml__update__section}]" ]; then
      __toml__update__in_section=true
    elif __toml__is_header "$__toml__update__line"; then
      __toml__update__in_section=false
    fi

    if $__toml__update__in_section && ! $__toml__update__replaced \
      && __toml__key_matches "$__toml__update__line" "$__toml__update__key"; then
      echo "${__toml__update__key} = ${__toml__update__value}"
      __toml__update__replaced=true
    else
      echo "$__toml__update__line"
    fi
  done < "$__toml__update__file" > "$__toml__update__temp_file"
  mv "$__toml__update__temp_file" "$__toml__update__file"
}

__toml__replace_value_in_file() {
  __toml__replace_val__file="$1"
  __toml__replace_val__section="$2"
  __toml__replace_val__key="$3"
  __toml__replace_val__old="$4"
  __toml__replace_val__new="$5"
  __toml__replace_val__temp_file="${__toml__replace_val__file}.tmp"
  __toml__replace_val__in_section=false

  while IFS= read -r __toml__replace_val__line; do
    if [ "$__toml__replace_val__line" = "[${__toml__replace_val__section}]" ]; then
      __toml__replace_val__in_section=true
    elif __toml__is_header "$__toml__replace_val__line"; then
      __toml__replace_val__in_section=false
    fi

    if $__toml__replace_val__in_section \
      && __toml__key_matches "$__toml__replace_val__line" "$__toml__replace_val__key" \
      && __toml__str_contains "$__toml__replace_val__line" "$__toml__replace_val__old"; then
      __toml__replace_val__line="$(__toml__str_replace_all "$__toml__replace_val__line" "$__toml__replace_val__old" "$__toml__replace_val__new")"
    fi

    echo "$__toml__replace_val__line"
  done < "$__toml__replace_val__file" > "$__toml__replace_val__temp_file"
  mv "$__toml__replace_val__temp_file" "$__toml__replace_val__file"
}

__toml__get__scan_file() {
  __toml__get__in_section=false

  while IFS= read -r __toml__get__line; do
    if [ "$__toml__get__line" = "[${__toml__get__section}]" ]; then
      __toml__get__in_section=true
    elif __toml__is_header "$__toml__get__line"; then
      $__toml__get__in_section && return
      __toml__get__in_section=false
    elif $__toml__get__in_section && __toml__key_matches "$__toml__get__line" "$__toml__get__key"; then
      __toml__get__value="$(__toml__unquote_value "$(__toml__line_value "$__toml__get__line")")"
      echo "$__toml__get__value"
      return
    fi
  done < "$__toml__get__file"
}

__toml__has_key__scan_file() {
  __toml__has_key__in_section=false

  while IFS= read -r __toml__has_key__line; do
    if [ "$__toml__has_key__line" = "[${__toml__has_key__section}]" ]; then
      __toml__has_key__in_section=true
    elif __toml__is_header "$__toml__has_key__line"; then
      $__toml__has_key__in_section && return 1
      __toml__has_key__in_section=false
    elif $__toml__has_key__in_section && __toml__key_matches "$__toml__has_key__line" "$__toml__has_key__key"; then
      return 0
    fi
  done < "$__toml__has_key__file"

  return 1
}

__toml__inline_set__replace_field() {
  echo "$__toml__inline_set__line" \
    | sed -E "s/([{,][[:space:]]*)${__toml__inline_set__field}[[:space:]]*=[[:space:]]*\"[^\"]*\"/\\1${__toml__inline_set__field} = ${__toml__inline_set__value}/"
}

__toml__inline_set__insert_field() {
  if printf '%s\n' "$__toml__inline_set__line" | grep -q '{[[:space:]]*}'; then
    echo "$__toml__inline_set__line" \
      | sed -E "s/\{[[:space:]]*\}/{ ${__toml__inline_set__field} = ${__toml__inline_set__value} }/"
  else
    echo "$__toml__inline_set__line" \
      | sed -E "s/[[:space:]]*\}/, ${__toml__inline_set__field} = ${__toml__inline_set__value} }/"
  fi
}

__toml__inline_remove__strip_field() {
  echo "$__toml__inline_remove__line" \
    | sed -E "s/,[[:space:]]*${__toml__inline_remove__field}[[:space:]]*=[[:space:]]*\"[^\"]*\"//; s/(\{[[:space:]]*)${__toml__inline_remove__field}[[:space:]]*=[[:space:]]*\"[^\"]*\"[[:space:]]*(,[[:space:]]*)*/\\1/"
}

: <<'PUB_FUN'
Reads a value from a [section] by key name.
Returns the raw value (unquoted for strings, as-is for booleans/numbers).
Returns empty string if not found.

  toml_get "Cargo.toml" "package" "version"
  toml_get "Cargo.toml" "workspace.package" "edition"
PUB_FUN
toml_get() {
  __toml__get__file="$1"
  __toml__get__section="$2"
  __toml__get__key="$3"

  __toml__get__resolved="$(__toml__resolve_dotted "$__toml__get__file" "$__toml__get__section" "$__toml__get__key")"
  __toml__get__section="${__toml__get__resolved%% *}"
  __toml__get__key="${__toml__get__resolved#* }"

  __toml__get__scan_file
}

: <<'PUB_FUN'
Sets a key in a section. Updates if exists, appends before the next section
header if not. Creates the section if it doesn't exist.

  toml_set "Cargo.toml" "package" "version" '"1.2.3"'
PUB_FUN
toml_set() {
  __toml__set__file="$1"
  __toml__set__section="$2"
  __toml__set__key="$3"
  __toml__set__value="$4"

  __toml__set__resolved="$(__toml__resolve_dotted "$__toml__set__file" "$__toml__set__section" "$__toml__set__key")"
  __toml__set__section="${__toml__set__resolved%% *}"
  __toml__set__key="${__toml__set__resolved#* }"

  if ! toml_has_key "$__toml__set__file" "$__toml__set__section" "$__toml__set__key"; then
    __toml__append_to_section "$__toml__set__file" "$__toml__set__section" "$__toml__set__key" "$__toml__set__value"
    return
  fi

  __toml__update_key_in_file "$__toml__set__file" "$__toml__set__section" "$__toml__set__key" "$__toml__set__value"
}

: <<'PUB_FUN'
Returns 0 if key exists in section, 1 otherwise.

  toml_has_key "Cargo.toml" "package" "version"
PUB_FUN
toml_has_key() {
  __toml__has_key__file="$1"
  __toml__has_key__section="$2"
  __toml__has_key__key="$3"

  __toml__has_key__resolved="$(__toml__resolve_dotted "$__toml__has_key__file" "$__toml__has_key__section" "$__toml__has_key__key")"
  __toml__has_key__section="${__toml__has_key__resolved%% *}"
  __toml__has_key__key="${__toml__has_key__resolved#* }"

  __toml__has_key__scan_file
}

: <<'PUB_FUN'
Targeted replacement of a specific value for a key within a section.
Only replaces if the current value matches $old.

  toml_replace "Cargo.toml" "workspace.package" "version" "1.0.0" "2.0.0"
PUB_FUN
toml_replace() {
  __toml__replace__file="$1"
  __toml__replace__section="$2"
  __toml__replace__key="$3"
  __toml__replace__old="$4"
  __toml__replace__new="$5"

  __toml__replace__resolved="$(__toml__resolve_dotted "$__toml__replace__file" "$__toml__replace__section" "$__toml__replace__key")"
  __toml__replace__section="${__toml__replace__resolved%% *}"
  __toml__replace__key="${__toml__replace__resolved#* }"

  __toml__replace_value_in_file "$__toml__replace__file" "$__toml__replace__section" "$__toml__replace__key" "$__toml__replace__old" "$__toml__replace__new"
}

: <<'PUB_FUN'
Sets a field within a TOML inline table on a single line.
If the field exists, replaces its value. If not, inserts before the closing brace.
Returns the modified line on stdout.

  toml_inline_set 'foo = { path = "bar", version = "=1.0" }' "version" '"=2.0"'
  toml_inline_set 'foo = { path = "bar" }' "version" '"=2.0"'
PUB_FUN
toml_inline_set() {
  __toml__inline_set__line="$1"
  __toml__inline_set__field="$2"
  __toml__inline_set__value="$3"

  if __toml__inline_has_field "$__toml__inline_set__line" "$__toml__inline_set__field"; then
    __toml__inline_set__replace_field
  else
    __toml__inline_set__insert_field
  fi
}

: <<'PUB_FUN'
Removes a field from a TOML inline table on a single line.
Handles leading comma (`, field = "val"`) and trailing comma (`field = "val", `).
No-op if the field is not present. Returns the modified line on stdout.

  toml_inline_remove 'foo = { path = "bar", registry = "internal" }' "registry"
  # → 'foo = { path = "bar" }'
PUB_FUN
toml_inline_remove() {
  __toml__inline_remove__line="$1"
  __toml__inline_remove__field="$2"

  if __toml__inline_has_field "$__toml__inline_remove__line" "$__toml__inline_remove__field"; then
    __toml__inline_remove__strip_field
  else
    echo "$__toml__inline_remove__line"
  fi
}
