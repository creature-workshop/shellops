#!/usr/bin/env bats
# Covers lib/csv/api.sh: the parser and the writer against a fixture with
# every awkward case, the round trip between them, a ragged table padded
# to its width, and an open quote refused.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/csv/api.sh"
  FIXTURES="$SHELLOPS_DIR/lib/csv/fixtures"
  ROWS="$(@compact "$(cat "$FIXTURES/awkward.rows.json")")"
}

@test "csv__rows: every awkward case of the fixture parses to its rows, and an open quote fails" {
  parsed="$(csv__rows "$FIXTURES/awkward.csv")"
  [ "$(@compact "$parsed")" = "$ROWS" ]
  run csv__rows "$FIXTURES/unterminated.csv"
  assert_failure
  assert_output --partial "a quoted cell is still open"
}

@test "csv__lines: the rows write back as the fixture byte for byte, and a ragged table is padded to its width" {
  csv__lines "$ROWS" > "$BATS_TEST_TMPDIR/out.csv"
  cmp "$BATS_TEST_TMPDIR/out.csv" "$FIXTURES/awkward.csv"
  [ "$(csv__lines '[["a","b"],["c"],[]]')" = "$(printf 'a,b\nc,\n,')" ]
}

@test "csv__rows then csv__lines: a file round-trips byte for byte" {
  parsed="$(csv__rows "$FIXTURES/awkward.csv")"
  csv__lines "$parsed" > "$BATS_TEST_TMPDIR/again.csv"
  cmp "$BATS_TEST_TMPDIR/again.csv" "$FIXTURES/awkward.csv"
}

@test "csv__width: the widest row's cells, 0 for no rows" {
  [ "$(csv__width '[["a","b"],["c"]]')" = "2" ]
  [ "$(csv__width '[]')" = "0" ]
}
