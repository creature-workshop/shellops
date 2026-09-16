#!/bin/sh

:<<'DOC'
A type with new: a temperature built from a reading and its scale, C or F,
so the constructor takes two parts. A new that answers a word tests that the
constructor holds new to is.
DOC
@type.reading() {
  reading_is() {
    int_is "$1"
  }

  reading_from() {
    reading_is "$1" || return 1
    printf '%s\n' "$1"
  }

  reading_new() {
    case "$2" in
      C) printf '%s\n' "$1" ;;
      F) printf '%s\n' "$(( ($1 - 32) * 5 / 9 ))" ;;
      warm) printf 'warm\n' ;;
      *) return 1 ;;
    esac
  }
}
