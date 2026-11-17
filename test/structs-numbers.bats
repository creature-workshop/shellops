#!/usr/bin/env bats
# The struct number family and its strictness: @int and @number construct a
# struct number from a spelling, refusing anything else, and @is_int /
# @is_number read one back. A constructed number lands in a struct as a
# number, never as the string a printf would have made of it.

setup() {
  load helpers/json_setup.bash
}

@test "@int: an integer prints as itself and reads back as a number" {
  assert_equal "$(@int 12)" '12'
  assert_equal "$(@int -3)" '-3'
  assert_equal "$(@int 0)" '0'
  @typeof type "$(@int 12)"
  assert_equal "$type" 'number'
}

@test "@int: a fraction, letters, a leading zero, a space and the empty string fail, naming the value" {
  for value in 4.5 abc 007 '1 ' '' '+2' '1e3'; do
    run @int "$value"
    assert_failure
    assert_output --partial "@int: not of type int:"
  done
}

@test "@number: an integer, a fraction and an exponent print as themselves and read back as numbers" {
  assert_equal "$(@number 12)" '12'
  assert_equal "$(@number 1.5)" '1.5'
  assert_equal "$(@number -2e-3)" '-2e-3'
  @typeof type "$(@number 1.5)"
  assert_equal "$type" 'number'
  @typeof type "$(@number -2e-3)"
  assert_equal "$type" 'number'
}

@test "@number: a trailing point, a bare exponent, letters and the empty string fail, naming the value" {
  for value in '1.' 'e3' '1e' abc '' '.5' '01.5'; do
    run @number "$value"
    assert_failure
    assert_output --partial "@number: not of type number:"
  done
}

@test "@is_int / @is_number: only the canonical spellings succeed" {
  run @is_int 42
  assert_success
  run @is_int 4.2
  assert_failure
  run @is_number 4.2
  assert_success
  run @is_number '4.2 '
  assert_failure
  run @is_number ''
  assert_failure
}

@test "@is_zero: the struct integer 0 succeeds, other spellings and nothing fail" {
  run @is_zero 0
  assert_success
  for value in 1 -1 00 0.0 '' null ' 0'; do
    run @is_zero "$value"
    assert_failure
  done
}

@test "@is_zero: two or more arguments are a command, and its answer is tested" {
  @arr empty
  run @is_zero printing @len "$empty"
  assert_success
  @arr names a b
  run @is_zero printing @len "$names"
  assert_failure
  run @is_zero printf '%s' 0
  assert_success
}

@test "a constructed number lands in a struct as a number, where a printed one lands as a string" {
  @wrap release 1
  @obj record '.limit' "$(@int 1)" '.rate' "$(@number 0.5)" '.spelled' "$release"
  @typeof type "$record" '.limit'
  assert_equal "$type" 'number'
  @typeof type "$record" '.rate'
  assert_equal "$type" 'number'
  @typeof type "$record" '.spelled'
  assert_equal "$type" 'string'
  @get limit "$record" '.limit'
  assert_equal "$limit" '1'
}
