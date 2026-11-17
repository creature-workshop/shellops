#!/usr/bin/env bats
# The type kind: a struct scalar is a plugin whose methods are its plain
# functions, loaded at import with nothing re-homed and no subprocess, and
# bound to the two names a caller writes, @<name> and @is_<name>. @types lists
# the loaded types, @load_type loads one a caller imported, and @enum declares
# one at run time into the same registry.

setup() {
  load helpers/json_setup.bash
  load helpers/types_fixtures.bash
  import "$SHELLOPS_DIR/lib/kinds/lower.sh"
  PROJ="$BATS_TEST_TMPDIR"
  LOWERED="$(lowered_fixture_types "$PROJ")"
}

@test "@types: the four struct scalars load with structs, in load order" {
  @types types
  assert_equal "$(json_of "$types")" '["bool","int","number","string"]'
}

@test "@bool: the struct booleans construct and read back; anything else is refused naming the type" {
  assert_equal "$(@bool true)" 'true'
  assert_equal "$(@bool false)" 'false'
  @typeof type "$(@bool true)"
  assert_equal "$type" 'boolean'

  run @bool maybe
  assert_failure
  assert_output --partial "@bool: not of type bool: maybe"

  run @is_bool true
  assert_success
  run @is_bool yes
  assert_failure
}

@test "@string: a shell value is wrapped, and only the wrapped spelling reads back as one" {
  assert_equal "$(@string 'a b')" '"a b"'
  @typeof type "$(@string x)"
  assert_equal "$type" 'string'

  @wrap first x
  run @is_string "$first"
  assert_success
  run @is_string '""'
  assert_success
  run @is_string x
  assert_failure
  run @is_string '"'
  assert_failure
}

@test "a constructor with no value prints the type's zero value" {
  assert_equal "$(@bool)" 'false'
  assert_equal "$(@int)" '0'
  assert_equal "$(@number)" '0'
  assert_equal "$(@string)" '""'
}

@test "kinds__call: a type's methods answer by name, and a method the type leaves out is refused naming it" {
  run kinds__call type bool values
  assert_struct '[true,false]'
  run kinds__call type int is 12
  assert_success
  run kinds__call type int is 1.2
  assert_failure

  run kinds__call type int values
  assert_failure
  assert_output --partial "int does not answer values"
}

@test "@load_type: binds @<name> and @is_<name> for an imported plugin, and a second load is harmless" {
  import "$LOWERED/celsius.type.sh"
  @load_type celsius
  @load_type celsius

  assert_equal "$(@celsius 21)" '21'
  @types types
  assert_equal "$(json_of "$types")" '["bool","int","number","string","celsius"]'
  run @is_celsius -4
  assert_success
  run @celsius 21.5
  assert_failure
  assert_output --partial "@celsius: not of type celsius: 21.5"
}

@test "@load_type: a type without a zero value refuses the constructor with no argument" {
  import "$LOWERED/celsius.type.sh"
  @load_type celsius

  run @celsius
  assert_failure
  assert_output --partial "celsius does not answer default"
}

@test "@load_type: a type with new builds a value from several parts through the constructor, held to its is" {
  import "$LOWERED/reading.type.sh"
  @load_type reading

  assert_equal "$(@reading 212 F)" '100'
  assert_equal "$(@reading 21 C)" '21'

  run @reading 21 K
  assert_failure
  assert_output --partial "@reading: no reading from: 21 K"
  run @reading 21 warm
  assert_failure
  assert_output --partial "@reading: new answered no reading: warm"
}

@test "@load_types: discovers every lowered type under a directory, in name order, and a second load is harmless" {
  @load_types "$PROJ/lib/types"
  @load_types "$PROJ/lib/types"

  @types types
  assert_equal "$(json_of "$types")" '["bool","int","number","string","celsius","reading"]'
  assert_equal "$(@celsius 21)" '21'
  assert_equal "$(@reading 212 F)" '100'
}

@test "@load_types: a library directory with no lowered type loads nothing; one under neither owner is refused naming it" {
  @load_types "$PROJ/lib/nothing"
  @types types
  assert_equal "$(json_of "$types")" '["bool","int","number","string"]'

  run @load_types /elsewhere/lib/types
  assert_failure
  assert_output --partial "/elsewhere/lib/types is under neither SHELLOPS_DIR nor PROJ"
}

@test "@load_type: a name nothing defines, or a plugin missing a required method, is refused naming it" {
  run @load_type nothing
  assert_failure
  assert_output --partial "type nothing does not define is"

  @type.gappy() {
    gappy_is() { :; }
  }
  run @load_type gappy
  assert_failure
  assert_output --partial "type gappy does not define from"
}

@test "importing structs loads every type, and the bool, int and number families run, without a subprocess" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  envrc="$SHELLOPS_DIR/.envrc"
  forks__trace "$BATS_TEST_TMPDIR/import.txt" bash -c ". '$envrc'"
  forks__trace "$BATS_TEST_TMPDIR/types.txt" bash -c ". '$envrc'; @int 4; @is_int 4; @int; @number 1.5; @is_number -2e-3; @bool true; @is_bool false"
  assert_equal "$(forks__totals "$BATS_TEST_TMPDIR/types.txt")" "$(forks__totals "$BATS_TEST_TMPDIR/import.txt")"
}

@test "@load_types: discovering a directory of types starts no subprocess" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  envrc="$SHELLOPS_DIR/.envrc"
  forks__trace "$BATS_TEST_TMPDIR/import.txt" bash -c ". '$envrc'"
  forks__trace "$BATS_TEST_TMPDIR/dir.txt" bash -c ". '$envrc'; PROJ='$PROJ'; @load_types '$PROJ/lib/types'"
  assert_equal "$(forks__totals "$BATS_TEST_TMPDIR/dir.txt")" "$(forks__totals "$BATS_TEST_TMPDIR/import.txt")"
}
