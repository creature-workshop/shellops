#!/usr/bin/env bash
# shellcheck disable=SC2317  # indirect @is/@default dispatch

# Demo module type. FQN is module-scoped: module `cloud` + local name
# `datacenter` -> `cloud.datacenter`, independent of this file's stem.
@type.datacenter() {
    @is() {
        local val="$1"
        case "$val" in
            alpha|beta|production) @return "\"$val\"" ;;
            *) @throw "'$val' is not a valid datacenter (alpha|beta|production)"; return 1 ;;
        esac
    }

    @default() {
        @return "\"alpha\""
    }
}
