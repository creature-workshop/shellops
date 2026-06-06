#!/usr/bin/env bash

# Passthrough: any value is valid.
# TODO(OPS-236): replace raw jq once the JSON API is POSIX.
@type.string() {
  @is() {
    jq -Rn --arg value "$1" '$value'
  }

  @default() {
    printf '%s\n' '""'
  }
}
