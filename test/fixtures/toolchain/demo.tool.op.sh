#!/usr/bin/env bash

:<<'DOC'
A minimal tool plugin the tool kind's tests load from a copied-in path: its
methods say what they were handed, and it counts itself installed once the
marker file its requirements name exists.
DOC
@tool.demo() {
  @summary() {
    printf 'A demo tool.\n'
  }

  @install() {
    @get __tool_demo__get_1 "$1" '.version'
    printf 'installed demo %s\n' "$__tool_demo__get_1"
    @get __tool_demo__get_2 "$1" '.marker'
    touch "$__tool_demo__get_2"
  }

  @uninstall() {
    @get __tool_demo__get_3 "$1" '.version'
    printf 'uninstalled demo %s\n' "$__tool_demo__get_3"
    @get __tool_demo__get_4 "$1" '.marker'
    rm -f "$__tool_demo__get_4"
  }

  @installed() {
    @get __tool_demo__get_5 "$1" '.marker'
    @succeeds __tool_demo__out [ -f "$__tool_demo__get_5" ]
    println "$__tool_demo__out"
  }
}
