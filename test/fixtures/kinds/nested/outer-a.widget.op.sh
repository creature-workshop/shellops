#!/usr/bin/env bash

:<<'DOC'
The first widget the scan meets, with nothing behind it.
DOC
@widget.outer-a() {
  @summary() {
    printf 'Widget a.\n'
  }
}
