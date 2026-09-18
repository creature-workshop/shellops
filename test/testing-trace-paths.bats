#!/usr/bin/env bats

# The trace readers' path arithmetic (lib/testing/trace/paths.awk), read
# through a driver that normalizes each path and places it under a root.

setup() {
  load helpers/setup.bash
}

# The driver's line for one path and root: "<normalized>TAB<relative>".
placed() {
  printf '%s\t%s\n' "$1" "$2" \
    | awk \
      -f "$SHELLOPS_DIR/lib/testing/trace/paths.awk" \
      -f "$TEST_DIR/fixtures/trace/paths.awk"
}

@test "normalize: \".\" and empty segments fold away" {
  run placed /proj/./lib//a.sh /proj
  assert_output "$(printf '/proj/lib/a.sh\tlib/a.sh')"
}

@test "normalize: \"..\" takes the segment before it away, and never climbs above the root of the tree" {
  run placed /proj/lib/b/../a.sh /proj
  assert_output "$(printf '/proj/lib/a.sh\tlib/a.sh')"

  run placed /../../etc/passwd /proj
  assert_output "$(printf '/etc/passwd\t')"
}

@test "relative_to: a path under the root is repository-relative, the root itself and a path outside it are nothing" {
  run placed /proj/lib/a.sh /proj/
  assert_output "$(printf '/proj/lib/a.sh\tlib/a.sh')"

  run placed /proj /proj
  assert_output "$(printf '/proj\t')"

  run placed /project/lib/a.sh /proj
  assert_output "$(printf '/project/lib/a.sh\t')"
}
