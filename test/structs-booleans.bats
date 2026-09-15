#!/usr/bin/env bats
# The struct boolean family and its strictness: @true / @false / @null / @not /
# @succeeds / @fails, plus the @is_true / @is_false readers. Only the canonical
# spellings pass; shell-truthy stand-ins and the empty string fail.

setup() {
  load helpers/json_setup.bash
}

@test "@true / @false: the struct booleans" {
  assert_equal "$(@true)" 'true'
  assert_equal "$(@false)" 'false'
}

@test "@true / @false: structs reads them back as booleans" {
  assert_equal "$(@typeof "$(@true)")" 'boolean'
  assert_equal "$(@typeof "$(@false)")" 'boolean'
}

@test "@null: the struct null, read back as one" {
  assert_equal "$(@null)" 'null'
  assert_equal "$(@typeof "$(@null)")" 'null'
}

@test "@null: a value @defined refuses" {
  run @defined "$(@null)"
  assert_failure
}

@test "@is_true: the struct true succeeds" {
  run @is_true "$(@true)"
  assert_success
}

@test "@is_true: false, empty, and null fail" {
  run @is_true "$(@false)"
  assert_failure
  run @is_true ""
  assert_failure
  run @is_true "null"
  assert_failure
}

@test "@is_true: truthy stand-ins fail" {
  run @is_true 1
  assert_failure
  run @is_true yes
  assert_failure
  run @is_true TRUE
  assert_failure
}

@test "@is_false: the struct false succeeds" {
  run @is_false "$(@false)"
  assert_success
}

@test "@is_false: true fails" {
  run @is_false "$(@true)"
  assert_failure
}

@test "@is_false: falsey stand-ins fail" {
  run @is_false 0
  assert_failure
  run @is_false ""
  assert_failure
  run @is_false "null"
  assert_failure
}

@test "@not: each struct boolean prints the other" {
  run @not "$(@true)"
  assert_success
  assert_output 'false'
  run @not "$(@false)"
  assert_success
  assert_output 'true'
}

@test "@not: the result is still a struct boolean" {
  assert_equal "$(@typeof "$(@not "$(@false)")")" 'boolean'
}

@test "@not: a value that is not a struct boolean fails" {
  run @not ""
  assert_failure
  run @not "null"
  assert_failure
  run @not 1
  assert_failure
  run @not yes
  assert_failure
}

@test "@not: the failure says what it was handed" {
  run @not TRUE
  assert_failure
  assert_output --partial 'not a struct boolean: TRUE'
}

@test "@succeeds: a command that exits zero is true" {
  run @succeeds [ alpha = alpha ]
  assert_success
  assert_output 'true'
}

@test "@succeeds: a command that exits non-zero is false" {
  run @succeeds [ alpha = beta ]
  assert_success
  assert_output 'false'
}

@test "@succeeds: the failing command does not take a set -e caller down" {
  run bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; set -e; @succeeds false; echo reached"
  assert_success
  assert_line --index 0 'false'
  assert_line --index 1 'reached'
}

@test "@succeeds: stdin reaches the command" {
  assert_equal "$(printf 'alpha\n' | @succeeds grep -q alpha)" 'true'
  assert_equal "$(printf 'beta\n' | @succeeds grep -q alpha)" 'false'
}

@test "@fails: a command that exits non-zero is true" {
  run @fails [ alpha = beta ]
  assert_success
  assert_output 'true'
}

@test "@fails: a command that exits zero is false" {
  run @fails [ alpha = alpha ]
  assert_success
  assert_output 'false'
}

@test "@fails: the failing command does not take a set -e caller down" {
  run bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; set -e; @fails false; echo reached"
  assert_success
  assert_line --index 0 'true'
  assert_line --index 1 'reached'
}

@test "@fails: stdin reaches the command" {
  assert_equal "$(printf 'alpha\n' | @fails grep -q alpha)" 'false'
  assert_equal "$(printf 'beta\n' | @fails grep -q alpha)" 'true'
}

@test "@equals: the same string is true, a different one false, as struct booleans" {
  run @equals --json --json
  assert_success
  assert_output 'true'

  run @equals --json --check
  assert_success
  assert_output 'false'

  assert_equal "$(@not "$(@equals alpha beta)")" 'true'
}

@test "@equals: the empty string equals itself and nothing else" {
  assert_equal "$(@equals "" "")" 'true'
  assert_equal "$(@equals "" --json)" 'false'
}
