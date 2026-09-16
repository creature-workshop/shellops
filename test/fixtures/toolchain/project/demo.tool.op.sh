#!/usr/bin/env bash

:<<'DOC'
The demo tool plugin as a project declares it under the same name, so a
test can tell which of the two won.
DOC
@tool.demo() {
  @summary() {
    printf "A demo tool, the project's.\n"
  }

  @install() {
    :
  }

  @uninstall() {
    :
  }
}
