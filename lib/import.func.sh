#!/usr/bin/env bash

function import() {
    for script in "$@"; do
        [[ -f "$script" ]] || { echo "import: not found: $script" >&2; return 1; }

        source "$script"
    done
}