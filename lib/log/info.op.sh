#!/usr/bin/env bash

# Emit an info log line to stderr (stdout is the return channel).
@operation.info() {
    @in.string message

    @do() {
        printf 'INFO: %s\n' "$(@in message)" >&2
        @return
    }
}
