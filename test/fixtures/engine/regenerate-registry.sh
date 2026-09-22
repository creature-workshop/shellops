#!/usr/bin/env bash

# Regenerate the committed basic engine registry fixture:
#
#   bash test/fixtures/engine/regenerate-registry.sh > test/fixtures/engine/registry.basic.json
#
# The committed registry.basic.json is the verbatim output of this script --
# never hand-edit it. test/interpreter.bats runs this and asserts the output is
# byte-identical to the committed fixture, so registry drift is CI-enforced.
set -euo pipefail

# shellcheck source=../../helpers/interpreter.bash
source "$(cd "$(dirname "$0")/../../helpers" && pwd)/interpreter.bash"

interpreter_load_basic
interpreter__dump_registry_json
