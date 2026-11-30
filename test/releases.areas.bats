#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/setup.bash
  load helpers/releases.bash

  # The review reference is the forge's spelling (test/forge.api.bats covers
  # each forge's); here it is GitLab's, standing in for the dispatch.
  # shellcheck disable=SC2317
  forge__review_ref() { printf '!%s\n' "$1"; }
}

@test "releases__areas__tree: prints each area under its parent, with its count, its bar and its reviews" {
  run printing releases__areas__tree '[{"review_number":"745","labels":["area/cli","area/lib.forge"]},{"review_number":"746","labels":["area/lib.forge","type/fix"]}]'
  assert_success
  assert_line --index 0 "cli      1  ██████████░░░░░░░░░░  !745"
  assert_line --index 1 "lib      2  ████████████████████"
  assert_line --index 2 "  forge  2  ████████████████████  !745 !746"
}

@test "releases__areas__tree: lists the areas in alphabetical order, with the children of a node directly under it" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib-extra","area/lib.forge","area/cli","area/lib.areas"]}]'
  assert_success
  assert_line --index 0 --regexp '^cli '
  assert_line --index 1 --regexp '^lib '
  assert_line --index 2 --regexp '^  areas '
  assert_line --index 3 --regexp '^  forge '
  assert_line --index 4 --regexp '^lib-extra '
}

@test "releases__areas__tree: counts a review once for an area, however many of its labels are under that area" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib.forge","area/lib.git","area/lib"]}]'
  assert_success
  assert_line --index 0 "lib      1  ████████████████████"
}

@test "releases__areas__tree: names the reviews of a node with three, and gives the count alone for a node with four" {
  run printing releases__areas__tree '[{"review_number":"4","labels":["area/cli","area/docs"]},{"review_number":"3","labels":["area/cli","area/docs"]},{"review_number":"2","labels":["area/cli","area/docs"]},{"review_number":"1","labels":["area/cli"]}]'
  assert_success
  assert_line --index 0 "cli   4  ████████████████████"
  assert_line --index 1 "docs  3  ███████████████░░░░░  !2 !3 !4"
}

@test "releases__areas__tree: a review with no labels counts toward the total and touches no area" {
  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]},{"review_number":"2"}]'
  assert_success
  assert_output "cli  1  ██████████░░░░░░░░░░  !1"
}

@test "releases__areas__tree: the answer is empty when no review has an area label" {
  run printing releases__areas__tree '[{"review_number":"1","labels":["type/fix"]}]'
  assert_success
  assert_output ""
}
