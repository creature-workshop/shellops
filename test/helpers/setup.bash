#!/usr/bin/env bash

bats_require_minimum_version 1.5.0

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELLOPS_DIR="$(cd "$TEST_DIR/.." && pwd)"
export SHELLOPS_DIR
export PROJ="$TEST_DIR"

# The suite may itself run as one shard of a parallel CI job. A test that
# dispatches a run or writes a record is the one job unless it says otherwise.
unset CI_NODE_INDEX CI_NODE_TOTAL

source "$TEST_DIR/helpers/untraced.bash"

untraced source "$SHELLOPS_DIR/.envrc"

untraced load "$TEST_DIR/lib/bats-support/load.bash"
untraced load "$TEST_DIR/lib/bats-assert/load.bash"
source "$TEST_DIR/helpers/printing.bash"
untraced load "$TEST_DIR/helpers/structs.bash"
untraced load "$TEST_DIR/helpers/no_tools.bash"
