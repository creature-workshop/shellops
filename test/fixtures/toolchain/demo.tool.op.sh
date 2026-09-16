#!/usr/bin/env bash

:<<'DOC'
A minimal tool plugin the tool kind's tests load from a copied-in path: its
roles say what they were handed, and it counts itself installed once the
marker file its requirements name exists.
DOC
@tool.demo() {
  @summary() {
    printf 'A demo tool.\n'
  }

  @install() {
    printf 'installed demo %s\n' "$(@get "$1" '.version')"
    touch "$(@get "$1" '.marker')"
  }

  @uninstall() {
    printf 'uninstalled demo %s\n' "$(@get "$1" '.version')"
    rm -f "$(@get "$1" '.marker')"
  }

  @installed() {
    @succeeds [ -f "$(@get "$1" '.marker')" ]
  }
}
