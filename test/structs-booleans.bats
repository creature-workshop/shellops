#!/usr/bin/env bats
# The struct boolean family and its strictness: @true / @false / @null / @not /
# @succeeds / @fails, plus the @is_true / @is_false readers. Only the canonical
# spellings pass; shell-truthy stand-ins and the empty string fail.

setup() {
  load helpers/json_setup.bash
}

@test "@true / @false: the struct booleans" {
  @true at1
  assert_equal "$at1" 'true'
  @false at2
  assert_equal "$at2" 'false'
}

@test "@true / @false: structs reads them back as booleans" {
  @true at3
  @typeof at4 "$at3"
  assert_equal "$at4" 'boolean'
  @false at5
  @typeof at6 "$at5"
  assert_equal "$at6" 'boolean'
}

@test "@null: the struct null, read back as one" {
  @null at7
  assert_equal "$at7" 'null'
  @null at8
  @typeof at9 "$at8"
  assert_equal "$at9" 'null'
}

@test "@null: a value @defined refuses" {
  @null at10
  run @defined "$at10"
  assert_failure
}

@test "@is_true: the struct true succeeds" {
  @true at11
  run @is_true "$at11"
  assert_success
}

@test "@is_true: false, empty, and null fail" {
  @false at12
  run @is_true "$at12"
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
  @false at13
  run @is_false "$at13"
  assert_success
}

@test "@is_false: true fails" {
  @true at14
  run @is_false "$at14"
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
  @true at15
  run printing @not "$at15"
  assert_success
  assert_output 'false'
  @false at16
  run printing @not "$at16"
  assert_success
  assert_output 'true'
}

@test "@not: the result is still a struct boolean" {
  @false at17
  @not at18 "$at17"
  @typeof at19 "$at18"
  assert_equal "$at19" 'boolean'
}

@test "@not: a value that is not a struct boolean fails" {
  run printing @not ""
  assert_failure
  run printing @not "null"
  assert_failure
  run printing @not 1
  assert_failure
  run printing @not yes
  assert_failure
}

@test "@not: the failure says what it was handed" {
  run printing @not TRUE
  assert_failure
  assert_output --partial 'not a struct boolean: TRUE'
}

@test "@succeeds: a command that exits zero is true" {
  run printing @succeeds [ alpha = alpha ]
  assert_success
  assert_output 'true'
}

@test "@succeeds: a command that exits non-zero is false" {
  run printing @succeeds [ alpha = beta ]
  assert_success
  assert_output 'false'
}

@test "@succeeds: the failing command does not take a set -e caller down" {
  run bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; set -e; @succeeds ok false; println \"\$ok\"; echo reached"
  assert_success
  assert_line --index 0 'false'
  assert_line --index 1 'reached'
}

@test "@succeeds: stdin reaches the command" {
  assert_equal "$(printf 'alpha\n' | { @succeeds at_out grep -q alpha; println "$at_out"; })" 'true'
  assert_equal "$(printf 'beta\n' | { @succeeds at_out grep -q alpha; println "$at_out"; })" 'false'
}

@test "@fails: a command that exits non-zero is true" {
  run printing @fails [ alpha = beta ]
  assert_success
  assert_output 'true'
}

@test "@fails: a command that exits zero is false" {
  run printing @fails [ alpha = alpha ]
  assert_success
  assert_output 'false'
}

@test "@fails: the failing command does not take a set -e caller down" {
  run bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; set -e; @fails ok false; println \"\$ok\"; echo reached"
  assert_success
  assert_line --index 0 'true'
  assert_line --index 1 'reached'
}

@test "@fails: stdin reaches the command" {
  assert_equal "$(printf 'alpha\n' | { @fails at_out grep -q alpha; println "$at_out"; })" 'false'
  assert_equal "$(printf 'beta\n' | { @fails at_out grep -q alpha; println "$at_out"; })" 'true'
}

@test "@equals: the same string is true, a different one false, as struct booleans" {
  run printing @equals --json --json
  assert_success
  assert_output 'true'

  run printing @equals --json --check
  assert_success
  assert_output 'false'

  @equals at20 alpha beta
  @not at21 "$at20"
  assert_equal "$at21" 'true'
}

@test "@equals: the empty string equals itself and nothing else" {
  @equals at22 "" ""
  assert_equal "$at22" 'true'
  @equals at23 "" --json
  assert_equal "$at23" 'false'
}
