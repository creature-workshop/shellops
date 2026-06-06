#!/usr/bin/env bash

# TODO(OPS-236): replace raw jq once the JSON API is POSIX.
@type.object() {
  @is() {
    printf '%s' "$1" | jq -ce 'type == "object"' >/dev/null || {
      @throw "'$1' is not a valid JSON object"
      return 1
    }
    printf '%s' "$1" | jq -c .
  }

  @default() {
    printf '%s\n' '{}'
  }
}
