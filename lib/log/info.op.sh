#!/usr/bin/env bash
# shellcheck disable=SC3033,SC2317  # @-DSL names + indirect @do dispatch

# Emit an info log line to stderr (stdout is the return channel).
@operation.info() {
    @in.string message

    @do() {
        printf 'INFO: %s\n' "$(@in message)" >&2
        @return
    }
}
