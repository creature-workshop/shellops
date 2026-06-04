#!/usr/bin/env bash
# shellcheck disable=SC3033,SC2317  # @-DSL names + indirect @do dispatch

# Report the current git branch.
@operation.current-branch() {
    @out.string branch

    @do() {
        branch=$(git rev-parse --abbrev-ref HEAD)
        @out.string branch "$branch"
        @return.out
    }
}
