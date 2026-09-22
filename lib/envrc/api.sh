#!/bin/sh
# shellcheck disable=SC2034

: <<'MODULE'
API for getting and setting managed information in the project's environment settings
MODULE

__envrc__file="$PROJ/.envrc"
__envrc__slug_begin="@managed:begin"
__envrc__slug_end="@managed:end"
__envrc__schema='{"godot_url":"GODOT_URL","godot_version":"GODOT_VERSION"}'
__envrc__CACHE="$(@obj)"

: <<'PUB_FUN'
  Gets a particular variable from the project environment

  Usage: envrc__get <key>
PUB_FUN
envrc__get() {
  __envrc__get__key="$1"
  __envrc__get__var="$(@get "$__envrc__schema" ".$__envrc__get__key")"

  if [ "$__envrc__get__var" = "null" ]; then
    warn "Unknown project environment key: '$__envrc__get__key'"
    return 1
  fi

  __envrc__get__cached="$(@get "$__envrc__CACHE" ".$__envrc__get__var")"
  if [ "$__envrc__get__cached" = "null" ]; then
    __envrc__get__loaded="$(__envrc__load_variables)"
    __envrc__get__cached="$(@get "$__envrc__get__loaded" ".$__envrc__get__var")"
    __envrc__CACHE="$(@set "$__envrc__CACHE" ".$__envrc__get__var" "$(@encode_string "$__envrc__get__cached")")"
  fi

  printf '%s\n' "$__envrc__get__cached"
}

: <<'PUB_FUN'
  Sets a variable in the project environment.

  Usage: envrc__set <key> <value>
PUB_FUN
envrc__set() {
  __envrc__set__key="$1"
  __envrc__set__value="$2"
  __envrc__set__var="$(@get "$__envrc__schema" ".$__envrc__set__key")"

  if [ "$__envrc__set__var" = "null" ]; then
    warn "Unknown project environment key '$__envrc__set__key'"
    return 1
  fi

  __envrc__set__vars="$(__envrc__load_variables)"
  __envrc__set__vars="$(@set "$__envrc__set__vars" ".$__envrc__set__var" "$(@encode_string "$__envrc__set__value")")"
  __envrc__save_variables "$__envrc__set__vars"

  __envrc__CACHE="$(@set "$__envrc__CACHE" ".$__envrc__set__var" "$(@encode_string "$__envrc__set__value")")"
}

__envrc__get_managed_section() {
  __envrc__GMS_CONTENT="$(cat "$__envrc__file")"
  __envrc__GMS_CONTENT="${__envrc__GMS_CONTENT#*"$__envrc__slug_begin"}"
  __envrc__GMS_CONTENT="${__envrc__GMS_CONTENT%%"$__envrc__slug_end"*}"
  printf '%s\n' "$__envrc__GMS_CONTENT"
}

__envrc__load_variables() {
  __envrc__LOAD_SECTION="$(__envrc__get_managed_section)"
  __envrc__LOAD_VARS="$(@obj)"
  __envrc__LOAD_KEY_LIST="$(@keys "$__envrc__schema")"
  __envrc__LOAD_N="$(@len "$__envrc__LOAD_KEY_LIST")"
  __envrc__LOAD_I=0

  while [ "$__envrc__LOAD_I" -lt "$__envrc__LOAD_N" ]; do
    __envrc__LOAD_KEY="$(@get "$__envrc__LOAD_KEY_LIST" ".[$__envrc__LOAD_I]")"
    __envrc__LOAD_VAR="$(@get "$__envrc__schema" ".$__envrc__LOAD_KEY")"
    __envrc__LOAD_LINE="$(printf '%s\n' "$__envrc__LOAD_SECTION" | grep "${__envrc__LOAD_VAR}=" || true)"

    if ! @defined "$__envrc__LOAD_LINE"; then
      __envrc__LOAD_VARS="$(@set "$__envrc__LOAD_VARS" ".$__envrc__LOAD_VAR" '""')"
    else
      __envrc__LOAD_VAL="${__envrc__LOAD_LINE#*=}"
      __envrc__LOAD_VAL="$(printf '%s' "$__envrc__LOAD_VAL" | tr -d '"')"
      __envrc__LOAD_VARS="$(@set "$__envrc__LOAD_VARS" ".$__envrc__LOAD_VAR" "$(@encode_string "$__envrc__LOAD_VAL")")"
    fi

    __envrc__LOAD_I=$((__envrc__LOAD_I + 1))
  done

  printf '%s\n' "$__envrc__LOAD_VARS"
}

__envrc__save_variables() {
  __envrc__SAVE_VARS="$1"
  __envrc__SAVE_TMP="$(mktemp)"
  __envrc__SAVE_RANGE="/^# ${__envrc__slug_begin}/,/^# ${__envrc__slug_end}/"
  cp "$__envrc__file" "$__envrc__SAVE_TMP"

  __envrc__SAVE_KEY_LIST="$(@keys "$__envrc__SAVE_VARS")"
  __envrc__SAVE_N="$(@len "$__envrc__SAVE_KEY_LIST")"
  __envrc__SAVE_I=0

  while [ "$__envrc__SAVE_I" -lt "$__envrc__SAVE_N" ]; do
    __envrc__SAVE_VAR="$(@get "$__envrc__SAVE_KEY_LIST" ".[$__envrc__SAVE_I]")"
    __envrc__SAVE_VAL="$(@get "$__envrc__SAVE_VARS" ".$__envrc__SAVE_VAR")"

    if __envrc__exists_in_managed_block "$__envrc__SAVE_TMP" "^${__envrc__SAVE_VAR}="; then
      __envrc__SAVE_OLD="^${__envrc__SAVE_VAR}=.*"
      __envrc__SAVE_NEW="${__envrc__SAVE_VAR}=\"${__envrc__SAVE_VAL}\""
      sed -i "${__envrc__SAVE_RANGE}s|$__envrc__SAVE_OLD|$__envrc__SAVE_NEW|" "$__envrc__SAVE_TMP"
    else
      sed -i "/^# ${__envrc__slug_end}/i ${__envrc__SAVE_VAR}=\"${__envrc__SAVE_VAL}\"" "$__envrc__SAVE_TMP"
    fi

    __envrc__SAVE_I=$((__envrc__SAVE_I + 1))
  done

  mv "$__envrc__SAVE_TMP" "$__envrc__file"
}

__envrc__exists_in_managed_block() {
  __envrc__EXISTS_FILE="$1"
  __envrc__EXISTS_PATTERN="$2"
  __envrc__EXISTS_RANGE="/^# ${__envrc__slug_begin}/,/^# ${__envrc__slug_end}/p"
  sed -n "$__envrc__EXISTS_RANGE" "$__envrc__EXISTS_FILE" | grep -q "$__envrc__EXISTS_PATTERN"
}
