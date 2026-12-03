#!/usr/bin/env bash

# Report the current git branch.
@operation.current-branch() {
  @out.string branch

  @do() {
    checked_out=$(git rev-parse --abbrev-ref HEAD)
    @out.string branch "$checked_out"
    @return.out
  }
}
