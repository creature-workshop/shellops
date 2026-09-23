#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Shared drives: the ones the account can see, listed and read, and the
business drive found by its name once a run.

A shared drive owns its files, so a search narrowed to one, or a path
walked from its root, starts from the drive's id. The business drive is
the one the trackers live on: its name comes from the options'
business_drive, else GOOGLE_BUSINESS_DRIVE, and the id that name resolves
to is kept in a cache file beside the token's, so no caller carries the
raw id and no run looks it up twice. A drive keeps its id for life, so
the cache only misleads once a different drive takes the name, which
google__drive__forget_drives answers.
FRAGMENT

fingerprint__input GOOGLE_BUSINESS_DRIVE

__google__drive__drives__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'PUB_FUN'
Prints the file the drives found by name are kept in: GOOGLE_DRIVE_CACHE
when set, else google-drives.json in the shellops cache directory.
PUB_FUN
google__drive__cache() {
  printf '%s\n' "${GOOGLE_DRIVE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/shellops/google-drives.json}"
}

: <<'PUB_FUN'
Forgets every drive found by name, so the next lookup asks Google again.
PUB_FUN
google__drive__forget_drives() {
  rm -f "$(google__drive__cache)"
}

: <<'FUN'
Prints the drives kept in the cache, an array of {name, id}, empty when
nothing has been kept.
FUN
__google__drive__drives__cached() {
  __google__drive__drives__cached__file="$(google__drive__cache)"
  if [ -f "$__google__drive__drives__cached__file" ]; then
    cat "$__google__drive__drives__cached__file"
  else
    @arr
  fi
}

: <<'FUN'
Prints the cached id of the drive named $1, or nothing when none is kept.
FUN
__google__drive__drives__cached_id() {
  __google__drive__drives__cached_id__matches="$(@filter "$(__google__drive__drives__cached)" ".name == $(@wrap "$1")")"
  __google__drive__drives__cached_id__match="$(@first "$__google__drive__drives__cached_id__matches")"
  if @defined "$__google__drive__drives__cached_id__match"; then
    @get "$__google__drive__drives__cached_id__match" '.id'
  fi
}

: <<'FUN'
Keeps drive id $2 under name $1 in the cache, the file readable by its
owner alone as the token's is.
FUN
__google__drive__drives__remember() {
  __google__drive__drives__remember__file="$(google__drive__cache)"
  mkdir -p "$(dirname "$__google__drive__drives__remember__file")"
  __google__drive__drives__remember__entry="$(@obj '.name' "$1" '.id' "$2")"
  __google__drive__drives__remember__kept="$(@push "$(__google__drive__drives__cached)" "$__google__drive__drives__remember__entry")"
  (umask 077; printf '%s\n' "$__google__drive__drives__remember__kept" > "$__google__drive__drives__remember__file")
}

: <<'FUN'
The fields mask a drive verb answers with: options $1's .fields when
set, else the ones drive.fields names.
FUN
__google__drive__drives__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__drives__DIR/drive.fields")"
}

: <<'PUB_FUN'
Prints the shared drives the account can see as the account in options
$1, every page joined into one array.

    google__drive__list_drives "$opts"  ->  [{"id":"0ADTr…","name":"kernelle-soft"}]
PUB_FUN
google__drive__list_drives() {
  __google__drive__list_drives__fields="$(__google__drive__drives__fields "$1")"
  google__paginate drive drives "$(@obj '.fields' "$__google__drive__list_drives__fields")" drives "$1"
}

: <<'PUB_FUN'
Prints shared drive $1 as the account in options $2.

    google__drive__get_drive 0ADTr "$opts"  ->  {"id":"0ADTr…","name":"kernelle-soft"}
PUB_FUN
google__drive__get_drive() {
  __google__drive__get_drive__fields="$(__google__drive__drives__fields "$2")"
  google__get drive "drives/$1" "$(@obj '.fields' "$__google__drive__get_drive__fields")" "$2"
}

: <<'FUN'
Prints the name of the business drive the options $1 name, else the one
GOOGLE_BUSINESS_DRIVE names, or fails when neither does.
FUN
__google__drive__drives__business_name() {
  __google__drive__drives__business_name__name="$(@get "$1" '.business_drive' "${GOOGLE_BUSINESS_DRIVE:-}")"
  if ! @defined "$__google__drive__drives__business_name__name"; then
    error "GOOGLE_BUSINESS_DRIVE is not set: it names the business shared drive"
    return 1
  fi
  printf '%s\n' "$__google__drive__drives__business_name__name"
}

: <<'FUN'
Prints the id of the one shared drive named $1 as the account in options
$2, or fails naming it when none or several carry the name.
FUN
__google__drive__drives__id_named() {
  __google__drive__drives__id_named__drives="$(google__drive__list_drives "$2")" || return 1
  __google__drive__drives__id_named__matches="$(@filter "$__google__drive__drives__id_named__drives" ".name == $(@wrap "$1")")"
  __google__drive__drives__id_named__count="$(@len "$__google__drive__drives__id_named__matches")"
  if [ "$__google__drive__drives__id_named__count" -eq 0 ]; then
    error "drive: no shared drive named '$1'"
    return 1
  fi
  if [ "$__google__drive__drives__id_named__count" -gt 1 ]; then
    error "drive: $__google__drive__drives__id_named__count shared drives are named '$1'; expected one"
    return 1
  fi
  __google__drive__drives__id_named__drive="$(@first "$__google__drive__drives__id_named__matches")"
  @get "$__google__drive__drives__id_named__drive" '.id'
}

: <<'PUB_FUN'
Prints the id of the business drive as the account in options $1, found
by name the first time and read from the cache after.

    google__drive__business_drive "$opts"  ->  0ADTr0e9bzGxtUk9PVA
PUB_FUN
google__drive__business_drive() {
  __google__drive__business_drive__name="$(__google__drive__drives__business_name "$1")" || return 1
  __google__drive__business_drive__cached="$(__google__drive__drives__cached_id "$__google__drive__business_drive__name")"
  if @defined "$__google__drive__business_drive__cached"; then
    printf '%s\n' "$__google__drive__business_drive__cached"
    return 0
  fi
  __google__drive__business_drive__id="$(__google__drive__drives__id_named "$__google__drive__business_drive__name" "$1")" || return 1
  __google__drive__drives__remember "$__google__drive__business_drive__name" "$__google__drive__business_drive__id"
  printf '%s\n' "$__google__drive__business_drive__id"
}
