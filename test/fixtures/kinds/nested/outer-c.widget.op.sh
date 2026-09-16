#!/usr/bin/env bash

:<<'DOC'
The widget after the one that scanned: the one a clobbered walk would skip.
DOC
@widget.outer-c() {
  @summary() {
    printf 'Widget c.\n'
  }
}
