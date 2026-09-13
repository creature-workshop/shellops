#!/usr/bin/env bats

# A bats suite with one failing test, for a case that needs a real report
# with a failure in it.

@test "fails" {
  false
}
