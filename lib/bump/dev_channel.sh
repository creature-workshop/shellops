#!/bin/sh

:<<'FRAGMENT'
Dev channel resolution: the channel manifest.json declares a merge carrying no
channel label defaults to, whether a merge from a clean version opens a dev
series there, and the version that series starts at.

  default_channel                                    ->  dev
  __bump_api__opens_dev_series '["type/fix"]' stable  ->  false
  __bump_api__plan_dev <0.63.3> patch                 ->  <0.63.4-dev.1>
FRAGMENT

: <<'PUB_FUN'
Prints the channel a merge carrying no channel label plans on a clean
version, as manifest.json's default-channel declares it: dev or stable, and
dev when the manifest is silent, a repository with no manifest included. A
manifest that is present has to read; any other value fails.
PUB_FUN
default_channel() {
  if @is_false "$(manifest_present)"; then
    __bump_api__check_channel ""
    return
  fi

  __default_channel__channel="$(manifest_get default_channel)" || return 1
  __bump_api__check_channel "$__default_channel__channel"
}

: <<'FUN'
Prints the channel $1 when it is one a merge may default to, dev or stable;
fails naming the value otherwise. An empty value reads as dev, so a caller
that was handed nothing gets the manifest's own default.
FUN
__bump_api__check_channel() {
  case "${1:-dev}" in
    dev|stable)
      printf '%s\n' "${1:-dev}"
      ;;
    *)
      error "default-channel must be dev or stable, not '$1'"
      return 1
      ;;
  esac
}

: <<'FUN'
Prints true when a merge from a clean version opens a dev series rather than
cutting a release: meta/experimental asks for one on either channel, and the
dev channel gives one to every merge not carrying meta/release. Prints false
otherwise: the stable channel with no meta/experimental, or meta/release on
either.

  __bump_api__opens_dev_series '["type/fix"]' dev              ->  true
  __bump_api__opens_dev_series '["type/fix"]' stable           ->  false
  __bump_api__opens_dev_series '["meta/experimental"]' stable  ->  true
  __bump_api__opens_dev_series '["meta/release"]' dev          ->  false
FUN
__bump_api__opens_dev_series() {
  __bump_api__opens_dev_series__labels="$1"
  __bump_api__opens_dev_series__channel="$2"

  if @is_true "$(__bump_api__has_label "$__bump_api__opens_dev_series__labels" "meta/experimental")"; then
    @true
    return
  fi

  if @is_true "$(__bump_api__has_label "$__bump_api__opens_dev_series__labels" "meta/release")"; then
    @false
    return
  fi

  if [ "$__bump_api__opens_dev_series__channel" = "dev" ]; then
    @true
    return
  fi

  @false
}

: <<'FUN'
Takes a clean version struct and the bump level; echoes the struct bumped at
the level with the dev series opened.

  __bump_api__plan_dev <0.63.3> patch  ->  <0.63.4-dev.1>
FUN
__bump_api__plan_dev() {
  __bump_api__plan_dev__version="$(__bump_api__apply_bump "$1" "$2")"
  @set "$__bump_api__plan_dev__version" '.pre_type' "dev" '.pre_inc' 1
}
