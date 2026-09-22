#!/bin/sh
# shellcheck disable=SC2034

: <<'MODULE'
API for getting and setting managed information in the project's environment settings
MODULE

__envrc_api__file="$PROJ/.envrc"
__envrc_api__slug_begin="@managed:begin"
__envrc_api__slug_end="@managed:end"
__envrc_api__schema='{"godot_url":"GODOT_URL","godot_version":"GODOT_VERSION"}'
__envrc_api__cache="$(@obj)"

: <<'PUB_FUN'
  Gets a particular variable from the project environment

  Usage: envrc_get <key>
PUB_FUN
envrc_get() {
  __envrc__get__key="$1"
  __envrc__get__var="$(@get "$__envrc_api__schema" ".$__envrc__get__key")"

  if [ "$__envrc__get__var" = "null" ]; then
    warn "Unknown project environment key: '$__envrc__get__key'"
    return 1
  fi

  __envrc__get__cached="$(@get "$__envrc_api__cache" ".$__envrc__get__var")"
  if [ "$__envrc__get__cached" = "null" ]; then
    __envrc__get__loaded="$(__envrc_api__load_variables)"
    __envrc__get__cached="$(@get "$__envrc__get__loaded" ".$__envrc__get__var")"
    __envrc_api__cache="$(@set "$__envrc_api__cache" ".$__envrc__get__var" "$(@encode_string "$__envrc__get__cached")")"
  fi

  printf '%s\n' "$__envrc__get__cached"
}

: <<'PUB_FUN'
  Sets a variable in the project environment.

  Usage: envrc_set <key> <value>
PUB_FUN
envrc_set() {
  __envrc__set__key="$1"
  __envrc__set__value="$2"
  __envrc__set__var="$(@get "$__envrc_api__schema" ".$__envrc__set__key")"

  if [ "$__envrc__set__var" = "null" ]; then
    warn "Unknown project environment key '$__envrc__set__key'"
    return 1
  fi

  __envrc__set__vars="$(__envrc_api__load_variables)"
  __envrc__set__vars="$(@set "$__envrc__set__vars" ".$__envrc__set__var" "$(@encode_string "$__envrc__set__value")")"
  __envrc_api__save_variables "$__envrc__set__vars"

  __envrc_api__cache="$(@set "$__envrc_api__cache" ".$__envrc__set__var" "$(@encode_string "$__envrc__set__value")")"
}

__envrc_api__get_managed_section() {
  __envrc__gms__content="$(cat "$__envrc_api__file")"
  __envrc__gms__content="${__envrc__gms__content#*"$__envrc_api__slug_begin"}"
  __envrc__gms__content="${__envrc__gms__content%%"$__envrc_api__slug_end"*}"
  printf '%s\n' "$__envrc__gms__content"
}

__envrc_api__load_variables() {
  __envrc__load__section="$(__envrc_api__get_managed_section)"
  __envrc__load__vars="$(@obj)"
  __envrc__load__key_list="$(@keys "$__envrc_api__schema")"
  __envrc__load__n="$(@len "$__envrc__load__key_list")"
  __envrc__load__i=0

  while [ "$__envrc__load__i" -lt "$__envrc__load__n" ]; do
    __envrc__load__key="$(@get "$__envrc__load__key_list" ".[$__envrc__load__i]")"
    __envrc__load__var="$(@get "$__envrc_api__schema" ".$__envrc__load__key")"
    __envrc__load__line="$(printf '%s\n' "$__envrc__load__section" | grep "${__envrc__load__var}=" || true)"

    if ! @defined "$__envrc__load__line"; then
      __envrc__load__vars="$(@set "$__envrc__load__vars" ".$__envrc__load__var" '""')"
    else
      __envrc__load__val="${__envrc__load__line#*=}"
      __envrc__load__val="$(printf '%s' "$__envrc__load__val" | tr -d '"')"
      __envrc__load__vars="$(@set "$__envrc__load__vars" ".$__envrc__load__var" "$(@encode_string "$__envrc__load__val")")"
    fi

    __envrc__load__i=$((__envrc__load__i + 1))
  done

  printf '%s\n' "$__envrc__load__vars"
}

__envrc_api__save_variables() {
  __envrc__save__vars="$1"
  __envrc__save__tmp="$(mktemp)"
  __envrc__save__range="/^# ${__envrc_api__slug_begin}/,/^# ${__envrc_api__slug_end}/"
  cp "$__envrc_api__file" "$__envrc__save__tmp"

  __envrc__save__key_list="$(@keys "$__envrc__save__vars")"
  __envrc__save__n="$(@len "$__envrc__save__key_list")"
  __envrc__save__i=0

  while [ "$__envrc__save__i" -lt "$__envrc__save__n" ]; do
    __envrc__save__var="$(@get "$__envrc__save__key_list" ".[$__envrc__save__i]")"
    __envrc__save__val="$(@get "$__envrc__save__vars" ".$__envrc__save__var")"

    if __envrc_api__exists_in_managed_block "$__envrc__save__tmp" "^${__envrc__save__var}="; then
      __envrc__save__old="^${__envrc__save__var}=.*"
      __envrc__save__new="${__envrc__save__var}=\"${__envrc__save__val}\""
      sed -i "${__envrc__save__range}s|$__envrc__save__old|$__envrc__save__new|" "$__envrc__save__tmp"
    else
      sed -i "/^# ${__envrc_api__slug_end}/i ${__envrc__save__var}=\"${__envrc__save__val}\"" "$__envrc__save__tmp"
    fi

    __envrc__save__i=$((__envrc__save__i + 1))
  done

  mv "$__envrc__save__tmp" "$__envrc_api__file"
}

__envrc_api__exists_in_managed_block() {
  __envrc__exists__file="$1"
  __envrc__exists__pattern="$2"
  __envrc__exists__range="/^# ${__envrc_api__slug_begin}/,/^# ${__envrc_api__slug_end}/p"
  sed -n "$__envrc__exists__range" "$__envrc__exists__file" | grep -q "$__envrc__exists__pattern"
}
