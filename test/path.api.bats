#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/path/api.sh"
}

@test "path__is_under: prints true for a relative path that opens on the folder" {
  assert_equal "$(path__is_under adrs/0007-fragments/adr.md adrs)" true
}

@test "path__is_under: prints true for an absolute path that holds the folder's segments" {
  assert_equal "$(path__is_under /repo/docs/decisions/000034-a-climb.md docs/decisions)" true
}

@test "path__is_under: prints false when the folder's name is only part of a segment" {
  assert_equal "$(path__is_under notes/adrs.md adrs)" false
  assert_equal "$(path__is_under myadrs/0007-fragments/adr.md adrs)" false
}

@test "path__is_under: prints false for a path elsewhere" {
  assert_equal "$(path__is_under README.md adrs)" false
}

@test "path__basename: prints the last segment of a relative and of an absolute path" {
  assert_equal "$(path__basename adrs/000007-fragments/tables/kinds.md)" kinds.md
  assert_equal "$(path__basename /repo/adrs/000007-fragments)" 000007-fragments
  assert_equal "$(path__basename README.md)" README.md
}
