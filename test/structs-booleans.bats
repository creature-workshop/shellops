#!/usr/bin/env bats
# The struct boolean family and its strictness: @true / @false / @null / @not /
# @succeeds / @fails, plus the @is_true / @is_false readers. Only the canonical
# spellings pass; shell-truthy stand-ins and the empty string fail.

setup() {
  load helpers/json_setup.bash
}

@test "@true / @false: the struct booleans" {
  @true yes
  assert_equal "$yes" 'true'
  @false no
  assert_equal "$no" 'false'
}

@test "@true / @false: structs reads them back as booleans" {
  @true yes
  @typeof type "$yes"
  assert_equal "$type" 'boolean'
  @false no
  @typeof type "$no"
  assert_equal "$type" 'boolean'
}

@test "@null: the struct null, read back as one" {
  @null nothing
  assert_equal "$nothing" 'null'
  @null nothing
  @typeof type "$nothing"
  assert_equal "$type" 'null'
}

@test "@null: a value @defined refuses" {
  @null nothing
  run @defined "$nothing"
  assert_failure
}

@test "@is_true: the struct true succeeds" {
  @true yes
  run @is_true "$yes"
  assert_success
}

@test "@is_true: false, empty, and null fail" {
  @false no
  run @is_true "$no"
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
  @false no
  run @is_false "$no"
  assert_success
}

@test "@is_false: true fails" {
  @true yes
  run @is_false "$yes"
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
  @true yes
  run printing @not "$yes"
  assert_success
  assert_output 'false'
  @false no
  run printing @not "$no"
  assert_success
  assert_output 'true'
}

@test "@not: the result is still a struct boolean" {
  @false no
  @not value "$no"
  @typeof type "$value"
  assert_equal "$type" 'boolean'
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

  @equals value alpha beta
  @not first "$value"
  assert_equal "$first" 'true'
}

@test "@equals: the empty string equals itself and nothing else" {
  @equals value "" ""
  assert_equal "$value" 'true'
  @equals value "" --json
  assert_equal "$value" 'false'
}
