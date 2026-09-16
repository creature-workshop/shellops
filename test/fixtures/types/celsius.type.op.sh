#!/bin/sh

:<<'DOC'
A type the structs tests load by hand: a temperature in whole degrees, an
int, with no zero value, so the constructor with no argument refuses.
DOC
@type.celsius() {
  celsius_is() {
    int_is "$1"
  }

  celsius_from() {
    celsius_is "$1" || return 1
    printf '%s\n' "$1"
  }
}
