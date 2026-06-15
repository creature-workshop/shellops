#!/usr/bin/env bash

:<<'DOC'
Test Impact Analysis (TIA) facade -- the single entry point for the testing
module. TIA selects which tests to run for a change by mapping changed files to
areas, areas to test files, and test files to a framework runner.

Three layers, only the last of which may know a framework:

  resolver.sh   pure file/path/area logic
  adapter.sh    framework registry + contract
  frameworks/   concrete adapters, one per framework

A consumer imports only the adapter(s) its project actually runs, so a project
never loads frameworks it has no tests for:

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"
DOC

import \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh"
