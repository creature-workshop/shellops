#!/usr/bin/env bash

: <<'FUN'
Runs a structs value verb and prints the result it wrote, so that bats's
`run` can capture it in $output:

  run printing @get "$doc" '.a'
FUN
printing() {
  __printing__verb="$1"
  shift
  "$__printing__verb" __printing__out "$@" || return $?
  println "$__printing__out"
}
