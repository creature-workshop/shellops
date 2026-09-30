#!/bin/sh

: <<'MODULE'
API for getting and setting info in the project manifest.

Schema entries are either jq paths (start with . or [) or function names.
Function-valued entries are called to compute the value on first access.
MODULE

import \
  "$SHELLOPS_DIR/lib/self/config.sh" \
  "$SHELLOPS_DIR/lib/labels/api.sh"

__manifest__api_schema_file="$SHELLOPS_DIR/schema/manifest.schema.json"

# VAR: The root manifest.json, which manifest__set still writes: the release record lives there until the lock takes it (OPS-1460).
__manifest__api_file="$PROJ/manifest.json"

: <<'CONST'
Memoization keyed by logical schema key. A single struct object stands in for
the bash associative array we can't use in POSIX sh; cached values are always
defined (the read path only caches after the null/missing guard), so a missing
key is indistinguishable from an uncached one.
CONST
__manifest__API_CACHE="$(@obj)"

: <<'FUN'
Resolves a logical manifest key to its schema entry: either a jq path or the
name of a function that computes the value. Returns non-zero for unknown keys.

Usage: __manifest__api_schema_path <key>
FUN
__manifest__api_schema_path() {
  case "$1" in
    command_name)    echo '."command-name"' ;;
    description)     echo '.description' ;;
    org)             echo '.org' ;;
    repo)            echo '.repo' ;;
    latest)          echo '.latest' ;;
    stable)          echo '.stable' ;;
    bump__default_channel) echo '."default-channel" // "dev"' ;;
    bump__auto_promote_until) echo '."auto-promote-until" | if . == null then "stable" else tostring end' ;;
    promotion)       echo '.promotion // "default"' ;;
    releases)        echo '.releases' ;;
    major_name)      echo '.naming.major' ;;
    minor_name)      echo '.naming.minor' ;;
    patch_name)      echo '.naming.patch' ;;
    godot_version)   echo '.engines.godot.version' ;;
    godot_url)       echo '.engines.godot.url' ;;
    godot_supported) echo '.engines.godot.supported | join(",")' ;;
    linear_team)     echo '."linear-team"' ;;
    ecosystems)      echo '.ecosystems // {}' ;;
    cargo_declared)  echo '.ecosystems.cargo != null' ;;
    cargo_path)      echo '.ecosystems.cargo.path // "Cargo.toml"' ;;
    cargo_workspace) echo '.ecosystems.cargo.workspace | if . == null then true else . end' ;;
    agents_providers) echo '.agents.providers // {}' ;;
    labels)          echo 'labels__merged_labels' ;;
    *)               return 1 ;;
  esac
}

: <<'FUN'
Loads a jq-path manifest value into __manifest__GET_VALUE. Expects
__manifest__get__key and __manifest__get__path to be set by manifest__get.

Usage: __manifest__get__read_jq_path
FUN
__manifest__get__read_jq_path() {
  if ! __manifest__get__read_jq_path__manifest_get__manifest="$(__manifest__load)"; then
    log "Failed to read manifest key '$__manifest__get__key'"
    return 1
  fi

  if ! __manifest__GET_VALUE="$(@get "$__manifest__get__read_jq_path__manifest_get__manifest" "$__manifest__get__path")"; then
    log "Failed to read manifest.json key '$__manifest__get__key'"
    return 1
  elif [ "$__manifest__GET_VALUE" = "null" ]; then
    log "manifest.json key '$__manifest__get__key' is null or missing"
    return 1
  fi
}

: <<'FUN'
Computes a function-valued manifest key into __manifest__GET_VALUE. Expects
__manifest__get__key and __manifest__get__path to be set by manifest__get.

Usage: __manifest__get__read_function
FUN
__manifest__get__read_function() {
  if ! __manifest__GET_VALUE="$("$__manifest__get__path")"; then
    log "Failed to compute manifest.json key '$__manifest__get__key'"
    return 1
  fi
}

: <<'FUN'
Prints the project's manifest declaration as a struct, checked against
manifest.schema.json. Fails when the declaration is absent, does not parse,
or breaks the schema.

Usage: __manifest__load
FUN
__manifest__load() {
  __manifest__load__manifest="$(self__config__load manifest)" || return 1
  @validate "$__manifest__load__manifest" "$__manifest__api_schema_file" || return 1
  println "$__manifest__load__manifest"
}

: <<'PUB_FUN'
Prints true when the project carries a manifest declaration to read, false
when it does not. A reader that has a default for a silent manifest asks
this before reading, since a missing file and an unreadable one are
otherwise the same failure.

Usage: if @is_true "$(manifest__present)"; then ... fi
PUB_FUN
manifest__present() {
  self__config__present manifest
}

: <<'PUB_FUN'
  Gets a particular key from the kaitos manifest.

  Usage: manifest__get <key>
PUB_FUN
manifest__get() {
  __manifest__get__key="$1"

  if ! __manifest__get__path="$(__manifest__api_schema_path "$__manifest__get__key")"; then
    log "Unknown manifest.json key: '$__manifest__get__key'"
    return 1
  fi

  __manifest__get__cached="$(@get "$__manifest__API_CACHE" "$__manifest__get__key" '')"
  if @defined "$__manifest__get__cached"; then
    echo "$__manifest__get__cached"
    return 0
  fi

  case "$__manifest__get__path" in
    .* | \[*)
      __manifest__get__read_jq_path || return 1
      ;;
    *)
      __manifest__get__read_function || return 1
      ;;
  esac

  __manifest__API_CACHE="$(@set "$__manifest__API_CACHE" "$__manifest__get__key" "$__manifest__GET_VALUE")"

  echo "$__manifest__GET_VALUE"
}

: <<'PUB_FUN'
  Sets a particular key in the kaitos manifest.

  Usage: manifest__set <key> <value>
PUB_FUN
manifest__set() {
  __manifest__set__key="$1"
  __manifest__set__value="$2"

  if ! __manifest__set__path="$(__manifest__api_schema_path "$__manifest__set__key")"; then
    log "Unknown manifest.json key: '$__manifest__set__key'"
    return 1
  fi

  if ! __manifest__set__manifest="$(@load "$__manifest__api_file" "$__manifest__api_schema_file")"; then
    log "Failed to read manifest.json for update"
    return 1
  fi

  __manifest__set__temp_file="$(mktemp)"

  # @set's value typing mirrors `($v | tonumber? // $v)`: numeric strings are
  # injected as numbers (--argjson), everything else as a string (--arg).
  @set "$__manifest__set__manifest" "$__manifest__set__path" "$__manifest__set__value" > "$__manifest__set__temp_file"

  mv "$__manifest__set__temp_file" "$__manifest__api_file"

  __manifest__API_CACHE="$(@set "$__manifest__API_CACHE" "$__manifest__set__key" "$__manifest__set__value")"
}
