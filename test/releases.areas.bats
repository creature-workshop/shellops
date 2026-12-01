#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/setup.bash
  load helpers/releases.bash

  # What the forge calls a review is the adaptor's (test/forge.api.bats
  # covers each forge's); here it is GitLab's, standing in for the dispatch.
  # shellcheck disable=SC2317
  forge__review_noun() { @copy "$1" 'merge request'; }
}

@test "releases__areas__tree: a header row in Title Case, a rule, each area under its parent with its count and bar, then a totals row between two rules" {
  run printing releases__areas__tree '[{"review_number":"745","labels":["area/cli","area/lib.forge"]},{"review_number":"746","labels":["area/lib.forge","type/fix"]}]'
  assert_success
  assert_line --index 0 "Area         MRs    Heatmap"
  assert_line --index 1 "----------------------------------------"
  assert_line --index 2 "cli          1      ██████████░░░░░░░░░░"
  assert_line --index 3 "lib          2      ████████████████████"
  assert_line --index 4 "└── forge    2      ████████████████████"
  assert_line --index 5 "----------------------------------------"
  assert_line --index 6 "Total        2      ████████████████████"
  assert_line --index 7 "----------------------------------------"
}

@test "releases__areas__tree: the header of the count column is made from what the forge calls a review" {
  # shellcheck disable=SC2317
  forge__review_noun() { @copy "$1" 'pull request'; }

  run printing releases__areas__tree '[{"review_number":"9","labels":["area/docs"]}]'
  assert_success
  assert_line --index 0 "Area     PRs    Heatmap"
}

@test "releases__areas__tree: lists the areas in alphabetical order, and draws the children of a node under it as a tree" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib-extra","area/lib.forge","area/cli","area/lib.areas"]}]'
  assert_success
  assert_line --index 2 --regexp '^cli '
  assert_line --index 3 --regexp '^lib '
  assert_line --index 4 --regexp '^├── areas '
  assert_line --index 5 --regexp '^└── forge '
  assert_line --index 6 --regexp '^lib-extra '
}

@test "releases__areas__tree: counts a review once for an area, however many of its labels are under that area" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib.forge","area/lib.git","area/lib"]}]'
  assert_success
  assert_line --index 2 "lib          1      ████████████████████"
}

@test "releases__areas__tree: the bar is the share of all the reviews that touched the area" {
  run printing releases__areas__tree '[{"review_number":"4","labels":["area/cli","area/docs"]},{"review_number":"3","labels":["area/cli","area/docs"]},{"review_number":"2","labels":["area/cli","area/docs"]},{"review_number":"1","labels":["area/cli"]}]'
  assert_success
  assert_line --index 2 "cli      4      ████████████████████"
  assert_line --index 3 "docs     3      ███████████████░░░░░"
}

@test "releases__areas__tree: a review with no labels is in the totals row and touches no area" {
  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]},{"review_number":"2"}]'
  assert_success
  assert_line --index 2 "cli      1      ██████████░░░░░░░░░░"
  assert_line --index 4 "Total    2      ████████████████████"
}

@test "releases__areas__tree: the answer is empty when no review has an area label" {
  run printing releases__areas__tree '[{"review_number":"1","labels":["type/fix"]}]'
  assert_success
  assert_output ""
}
