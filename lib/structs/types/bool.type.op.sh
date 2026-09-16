#!/bin/sh

:<<'DOC'
The bool type: the struct booleans, true and false, and nothing else. The
zero value is false. lib/structs/type.sh says what the roles mean.

  @bool true   ->  true
  @bool yes    ->  fails
  @bool        ->  false
DOC
@type.bool() {
  bool_is() {
    @is_true "$1" || @is_false "$1"
  }

  bool_from() {
    bool_is "$1" || return 1
    printf '%s\n' "$1"
  }

  bool_default() {
    @false
  }

  bool_values() {
    @arr true false
  }
}
