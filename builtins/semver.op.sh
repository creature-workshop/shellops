#!/usr/bin/env bash

# Matches lib/versions.api.sh's pattern; prerelease allowed.
# TODO(OPS-237): share versions.api.sh's checker once it's POSIX.
@type.semver() {
  @is() {
    printf '%s' "$1" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z]+(\.[0-9]+)?)?$' || {
      @throw "'$1' is not valid semver"
      return 1
    }
    printf '%s\n' "\"$1\""
  }
}
