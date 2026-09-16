#!/usr/bin/env bash

:<<'DOC'
The one gadget, loaded by the scan a widget's import runs.
DOC
@gadget.inner() {
  @summary() {
    printf 'The inner gadget.\n'
  }
}
