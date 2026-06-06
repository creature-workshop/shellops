#!/usr/bin/env bash

# Engine masks the value in logs; any string is accepted.
# TODO(OPS-236): replace raw jq once the JSON API is POSIX.
@type.secret() {
  @is() {
    jq -Rn --arg value "$1" '$value'
  }

  @default() {
    printf '%s\n' '""'
  }
}
