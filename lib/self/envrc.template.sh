#!/usr/bin/env bash
# shellcheck disable=SC1091

PROJ="$(git rev-parse --show-toplevel)"
export PROJ

source "$PROJ/shell/.ops/.envrc"
