#!/usr/bin/env bats

# The trace selector's program (lib/testing/selectors/trace/select.awk):
# what the map fixture beside it selects and claims for a diff against the
# map's commit. The diff is handed in as the "<status>TAB<path>" lines
# git_diff_name_status prints.

setup() {
  load helpers/setup.bash

  SELECT="$SHELLOPS_DIR/lib/testing/selectors/trace/select.awk"
  MAP="$SHELLOPS_DIR/lib/testing/selectors/trace/map.fixture.json"
  SUITES='{"unit":{"runner":"bats","root":"test","glob":"*.bats"}}'
}

# Runs the program over the fixture for a diff ($1, a JSON array of lines)
# and the changed files ($2, a JSON array), under the suites ($3, the
# default set when omitted).
select_for() {
  @run_awk __select_for__out "$SELECT" "$(cat "$MAP")" \
    --with "$1" \
    --with "$2" \
    --with "${3:-$SUITES}" \
    --load "$SHELLOPS_DIR/lib/testing/testing.awk" || return 1
  println "$__select_for__out"
}

@test "select: a modified read selects the test that read it, and the file is claimed" {
  run select_for '["M\tlib/a.sh"]' '["lib/a.sh"]'
  assert_success
  assert_struct '{"tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: an added file a test probed for selects that test; one nothing probed for is unclaimed" {
  run select_for '["A\tlib/new.sh","A\tlib/zzz.sh"]' '["lib/new.sh","lib/zzz.sh"]'
  assert_success
  assert_struct '{"tests":{"unit":["test/a.bats"]},"claimed":["lib/new.sh"],"unclaimed":["lib/zzz.sh"],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: an added file is not a read, so a test that read a path of that name is not selected" {
  run select_for '["A\tlib/b.sh"]' '["lib/b.sh"]'
  assert_success
  assert_struct '{"tests":{},"claimed":["lib/b.sh"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: a deleted read selects the test that read it" {
  run select_for '["D\tlib/d.sh"]' '["lib/d.sh"]'
  assert_success
  assert_struct '{"tests":{"unit":["test/d.bats"]},"claimed":["lib/d.sh"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: a changed test file selects itself, and a new test file under a suite root is selected and claimed" {
  run select_for '["M\ttest/b.bats","A\ttest/c.bats"]' '["test/b.bats","test/c.bats"]'
  assert_success
  assert_struct '{"tests":{"unit":["test/b.bats","test/c.bats"]},"claimed":["test/b.bats","test/c.bats"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: a file the map has no record of is unclaimed and selects nothing" {
  run select_for '["M\tdocs/guide.md"]' '["docs/guide.md"]'
  assert_success
  assert_struct '{"tests":{},"claimed":[],"unclaimed":["docs/guide.md"],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: a suite marked out_of_tree is never selected by the map nor a ground for a claim, and its test files are no one's" {
  run select_for '["M\tlib/a.sh","A\ttest/c.bats"]' '["lib/a.sh","test/c.bats"]' '{"unit":{"runner":"bats","root":"test","glob":"*.bats","reach":"out_of_tree"}}'
  assert_success
  assert_struct '{"tests":{},"claimed":[],"unclaimed":["lib/a.sh","test/c.bats"],"known":{}}'
}

@test "select: the diff may reach past the changed files, and what it reaches is selected but not claimed" {
  # A change that landed between the map's commit and the review's base is
  # in the diff and selects its test; the review did not change it, so it
  # is no one's claim.
  run select_for '["M\tlib/a.sh","M\tlib/b.sh"]' '["lib/a.sh"]'
  assert_success
  assert_struct '{"tests":{"unit":["test/a.bats","test/b.bats"]},"claimed":["lib/a.sh"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}

@test "select: the tests the map holds an entry for are the ones it speaks for, whatever the diff" {
  run select_for '[]' '[]'
  assert_success
  assert_struct '{"tests":{},"claimed":[],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats","test/d.bats"]}}'
}
