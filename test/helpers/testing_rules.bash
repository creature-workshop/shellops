#!/usr/bin/env bash

# The rules that the testing awk programs share (lib/testing/testing.awk),
# for a test to call one at a time.

# Calls one function of lib/testing/testing.awk and prints what it returns
# as a struct: true or false, a quoted text, or a list.
#
#   testing_rule covers '["lib", "lib/string/api.sh"]'  ->  true
#
# args:
#   $1  The name of the function
#   $2  Its arguments, as a JSON list
testing_rule() {
  @run_awk __testing_rule__out "$TEST_DIR/helpers/testing_rules.awk" "$2" \
    --arg call "$1" \
    --load "$SHELLOPS_DIR/lib/testing/testing.awk" || return 1
  println "$__testing_rule__out"
}
