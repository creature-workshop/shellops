#!/usr/bin/env bash

:<<'DOC'
A minimal channel plugin the channel kind's tests load from a copied-in
path: its methods say what they were handed, it counts a tool installed once
the marker file its entry names exists, and it declares an alias, a
dependency and that dependency's default.
DOC
@channel.demo() {
  @summary() {
    printf 'A demo channel.\n'
  }

  @aliases() {
    @arr __channel_demo__out demo-alias
    println "$__channel_demo__out"
  }

  @install_tool() {
    @get __channel_demo__version "$2" '.version'
    printf 'installed %s %s\n' "$1" "$__channel_demo__version"
    @get __channel_demo__marker "$2" '.marker'
    touch "$__channel_demo__marker"
  }

  @uninstall_tool() {
    @get __channel_demo__version "$2" '.version'
    printf 'uninstalled %s %s\n' "$1" "$__channel_demo__version"
    @get __channel_demo__marker "$2" '.marker'
    rm -f "$__channel_demo__marker"
  }

  @probe() {
    @get __channel_demo__marker "$2" '.marker'
    @succeeds __channel_demo__out [ -f "$__channel_demo__marker" ]
    println "$__channel_demo__out"
  }

  @activate() {
    @get __channel_demo__version "$2" '.version'
    printf 'activated %s %s\n' "$1" "$__channel_demo__version"
  }

  @dependency() {
    printf 'demo-dep\n'
  }

  @dependency_default() {
    @obj __channel_demo__out '.channel' system '.version' 1.0.0
    println "$__channel_demo__out"
  }
}
