#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/setup.bash
  load helpers/releases.bash

  # What the forge calls a review is the adaptor's (test/forge.api.bats
  # covers each forge's); here it is GitLab's, standing in for the dispatch.
  # shellcheck disable=SC2317
  forge__review_noun() { @copy "$1" 'merge request'; }

  # The areas of a repository as areas__compute_areas prints them: cli, and
  # lib with forge and git under it. test/forge.bats is in the tests of both
  # forge and git.
  AREAS='{"cli":{"paths":["cli"]},"lib":{"paths":["lib"]},"lib.forge":{"paths":["lib/forge"],"tests":{"unit":["test/forge.bats"]}},"lib.git":{"paths":["lib/git"],"tests":{"unit":["test/forge.bats"]}}}'
  NO_AREAS='{}'
  NO_CHANGES=''
}

@test "releases__areas__tree: a header row in Title Case, a rule, each area under its parent with its count, changes and bar, then a totals row between two rules" {
  local changed
  changed="$(printf '4\t0\tcli/promote\n12\t3\tlib/forge/api.sh\n1\t1\tREADME.md')"

  run printing releases__areas__tree '[{"review_number":"745","labels":["area/cli","area/lib.forge"]},{"review_number":"746","labels":["area/lib.forge","type/fix"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 0 "Area         MRs    Changes    Heatmap"
  assert_line --index 1 "---------------------------------------------------"
  assert_line --index 2 "lib            2    +12  -3    ██████████████░░░░░░"
  assert_line --index 3 "└── forge      2    +12  -3    ██████████████░░░░░░"
  assert_line --index 4 "cli            1     +4  -0    ████░░░░░░░░░░░░░░░░"
  assert_line --index 5 "---------------------------------------------------"
  assert_line --index 6 "Total          2    +17  -4    ████████████████████"
  assert_line --index 7 "---------------------------------------------------"
}

@test "releases__areas__tree: the header of the count column is made from what the forge calls a review" {
  # shellcheck disable=SC2317
  forge__review_noun() { @copy "$1" 'pull request'; }

  run printing releases__areas__tree '[{"review_number":"9","labels":["area/docs"]}]' "$NO_AREAS" "$NO_CHANGES"
  assert_success
  assert_line --index 0 "Area     PRs    Changes    Heatmap"
}

@test "releases__areas__tree: lists the area with the most changed lines first, among the areas under one parent" {
  local changed
  changed="$(printf '1\t0\tcli/promote\n2\t0\tlib/forge/api.sh\n6\t3\tlib/git/api.sh')"

  run printing releases__areas__tree '[{"review_number":"9","labels":["area/cli","area/lib.forge","area/lib.git"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 --regexp '^lib '
  assert_line --index 3 --regexp '^├── git '
  assert_line --index 4 --regexp '^└── forge '
  assert_line --index 5 --regexp '^cli '
}

@test "releases__areas__tree: lists areas with the same number of changed lines in alphabetical order, and draws the children of a node under it as a tree" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib-extra","area/lib.forge","area/cli","area/lib.areas"]}]' "$NO_AREAS" "$NO_CHANGES"
  assert_success
  assert_line --index 2 --regexp '^cli '
  assert_line --index 3 --regexp '^lib '
  assert_line --index 4 --regexp '^├── areas '
  assert_line --index 5 --regexp '^└── forge '
  assert_line --index 6 --regexp '^lib-extra '
}

@test "releases__areas__tree: counts a review once for an area, however many of its labels are under that area" {
  run printing releases__areas__tree '[{"review_number":"9","labels":["area/lib.forge","area/lib.git","area/lib"]}]' "$NO_AREAS" "$NO_CHANGES"
  assert_success
  assert_line --index 2 "lib            1     +0  -0    ░░░░░░░░░░░░░░░░░░░░"
}

@test "releases__areas__tree: the bar is the area's share of all the lines added and removed" {
  local changed
  changed="$(printf '30\t10\tcli/promote\n25\t5\tlib/forge/api.sh\n9\t0\tlib/git/api.sh\n1\t0\tlib/import.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli","area/lib.forge","area/lib.git"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli            1    +30  -10    ██████████░░░░░░░░░░"
  assert_line --index 3 "lib            1    +35   -5    ██████████░░░░░░░░░░"
  assert_line --index 4 "├── forge      1    +25   -5    ████████░░░░░░░░░░░░"
  assert_line --index 5 "└── git        1     +9   -0    ██░░░░░░░░░░░░░░░░░░"
  assert_line --index 7 "Total          1    +65  -15    ████████████████████"
}

@test "releases__areas__tree: one changed line among many still fills a cell of the bar" {
  local changed
  changed="$(printf '500\t0\tcli/promote\n1\t0\tlib/git/api.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli","area/lib.git"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli          1    +500  -0    ████████████████████"
  assert_line --index 4 "└── git      1      +1  -0    █░░░░░░░░░░░░░░░░░░░"
}

@test "releases__areas__tree: a review with no labels is in the totals row and touches no area, and the bars are empty when no line changed" {
  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]},{"review_number":"2"}]' "$NO_AREAS" "$NO_CHANGES"
  assert_success
  assert_line --index 2 "cli        1     +0  -0    ░░░░░░░░░░░░░░░░░░░░"
  assert_line --index 4 "Total      2     +0  -0    ░░░░░░░░░░░░░░░░░░░░"
}

@test "releases__areas__tree: the lines of a file count for its area and for each area above it" {
  local changed
  changed="$(printf '12\t3\tlib/forge/api.sh\n5\t2\tlib/git/api.sh\n1\t0\tlib/import.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/lib.forge","area/lib.git"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "lib            1    +18  -5    ████████████████████"
  assert_line --index 3 "├── forge      1    +12  -3    █████████████░░░░░░░"
  assert_line --index 4 "└── git        1     +5  -2    ██████░░░░░░░░░░░░░░"
}

@test "releases__areas__tree: a file in the tests of two areas counts for each, and once for the area above them" {
  local changed
  changed="$(printf '10\t4\ttest/forge.bats')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/lib.forge","area/lib.git"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "lib            1    +10  -4    ████████████████████"
  assert_line --index 3 "├── forge      1    +10  -4    ████████████████████"
  assert_line --index 4 "└── git        1    +10  -4    ████████████████████"
}

@test "releases__areas__tree: the totals row counts the lines of a file that is in no area" {
  local changed
  changed="$(printf '1\t0\tcli/promote\n7\t7\tREADME.md')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli        1     +1  -0    █░░░░░░░░░░░░░░░░░░░"
  assert_line --index 4 "Total      1     +8  -7    ████████████████████"
}

@test "releases__areas__tree: a binary file counts as no lines" {
  local changed
  changed="$(printf -- '-\t-\tcli/logo.png\n2\t1\tcli/promote')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli        1     +2  -1    ████████████████████"
}

@test "releases__areas__tree: lines in an area that no review touched are in the totals row and make no row" {
  local changed
  changed="$(printf '1\t0\tcli/promote\n9\t9\tlib/forge/api.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli        1     +1  -0    █░░░░░░░░░░░░░░░░░░░"
  assert_line --index 3 "-----------------------------------------------"
  assert_line --index 4 "Total      1    +10  -9    ████████████████████"
}

@test "releases__areas__tree: right-aligns the count, the lines added and the lines removed under right-aligned headers, so the digits are in line down each column" {
  local changed
  changed="$(printf '7\t0\tcli/promote\n1250\t340\tlib/forge/api.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli","area/lib.forge"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "lib            1    +1,250  -340    ████████████████████"
  assert_line --index 4 "cli            1        +7    -0    █░░░░░░░░░░░░░░░░░░░"
  assert_line --index 6 "Total          1    +1,257  -340    ████████████████████"
}

@test "releases__areas__tree: writes a number of changed lines with a comma between each group of three digits" {
  local changed
  changed="$(printf '12	1000000	cli/promote
999	1000	lib/forge/api.sh')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["area/cli","area/lib.forge"]}]' "$AREAS" "$changed"
  assert_success
  assert_line --index 2 "cli            1       +12  -1,000,000    ████████████████████"
  assert_line --index 3 "lib            1      +999      -1,000    █░░░░░░░░░░░░░░░░░░░"
  assert_line --index 6 "Total          1    +1,011  -1,001,000    ████████████████████"
}

@test "releases__areas__tree: the table is empty when no review has an area label" {
  local changed
  changed="$(printf '1\t0\tcli/promote')"

  run printing releases__areas__tree '[{"review_number":"1","labels":["type/fix"]}]' "$AREAS" "$changed"
  assert_success
  assert_output ""
}
