#!/usr/bin/env bash

:<<'DOC'
A minimal channel plugin the channel kind's tests load from a copied-in
path: its roles say what they were handed, it counts a tool installed once
the marker file its entry names exists, and it declares an alias, a
dependency and that dependency's default.
DOC
@channel.demo() {
  @summary() {
    printf 'A demo channel.\n'
  }

  @aliases() {
    @arr demo-alias
  }

  @install_tool() {
    printf 'installed %s %s\n' "$1" "$(@get "$2" '.version')"
    touch "$(@get "$2" '.marker')"
  }

  @uninstall_tool() {
    printf 'uninstalled %s %s\n' "$1" "$(@get "$2" '.version')"
    rm -f "$(@get "$2" '.marker')"
  }

  @probe() {
    @succeeds [ -f "$(@get "$2" '.marker')" ]
  }

  @activate() {
    printf 'activated %s %s\n' "$1" "$(@get "$2" '.version')"
  }

  @dependency() {
    printf 'demo-dep\n'
  }

  @dependency_default() {
    @obj '.channel' system '.version' 1.0.0
  }
}
