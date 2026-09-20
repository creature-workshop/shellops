#!/bin/sh

:<<'FRAGMENT'
The options struct ops git-bump hands plan_bump, read as the questions a plan
asks of it: which release level the flags name, which prerelease channel they
name, whether a release was asked for at all, and whether the run is releasing
the prerelease it starts from.

An absent field reads as the answer "no flag said so", so a flagless run falls
through every one of these to the auto bump.
FRAGMENT

__bump_api__is_release_bump() {
  @succeeds @defined "$(__bump_api__release_type "$1")"
}

__bump_api__is_prerelease_bump() {
  @succeeds @defined "$(__bump_api__prerelease_type "$1")"
}

__bump_api__is_releasing_prerelease() {
  __bump_api__is_releasing_prerelease__version="$1"
  __bump_api__is_releasing_prerelease__options="$2"

  __bump_api__is_releasing_prerelease__pre_type="$(@get "$__bump_api__is_releasing_prerelease__version" '.pre_type' '')"
  __bump_api__is_releasing_prerelease__release_requested="$(__bump_api__release_requested "$__bump_api__is_releasing_prerelease__options")"
  if @defined "$__bump_api__is_releasing_prerelease__pre_type" && @is_true "$__bump_api__is_releasing_prerelease__release_requested"; then
    @true
  else
    @false
  fi
}

__bump_api__release_type() {
  @get "$1" '.release_type' ''
}

__bump_api__prerelease_type() {
  @get "$1" '.prerelease_type' ''
}

__bump_api__release_requested() {
  @get "$1" '.release' 'false'
}
