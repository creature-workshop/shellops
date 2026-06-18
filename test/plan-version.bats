#!/usr/bin/env bats
# Tests stub library functions (latest_version, latest_tag_date,
# forge_merged_reviews_since, ...) so the planner runs in isolation.
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/cli/plan-version"

  # The main-side planner anchors on the last tag and aggregates the labels of
  # every code review merged since. Stub the git/forge edges so no real tag
  # lookup or network call happens.
  latest_version() { echo "0.0.8"; }
  latest_tag_date() { echo "2026-01-01T00:00:00Z"; }
  __bump_api__tag_exists() { return 1; }

  export CI_DEFAULT_BRANCH="main"
}

teardown() {
  unset CI_DEFAULT_BRANCH
}

# Stub the merged-code-review source to return one feature code review.
stub_one_feature_review() {
  forge_merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["type/feature"]}]'
  }
}

@test "main: prints the computed version to stdout and writes no manifest" {
  stub_one_feature_review

  # --separate-stderr keeps the bare version on $output; the human log lines
  # (Planned version: ...) go to $stderr.
  run --separate-stderr main
  assert_success
  assert_output "0.1.0"
}

@test "main: no merged code-review labels is a no-op (exit 0, no version printed)" {
  forge_merged_reviews_since() { echo '[]'; }

  run --separate-stderr main
  assert_success
  assert_output ""
}

@test "main: contradictory meta labels across code reviews is a hard error" {
  forge_merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["meta/promote"]},{"iid":2,"merged_at":"2026-02-02T00:00:00Z","labels":["meta/release"]}]'
  }

  run main
  assert_failure 1
  assert_output --partial "Contradictory"
}

@test "main: repeated meta/promote across code reviews does not false-conflict" {
  forge_merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["meta/promote","type/feature"]},{"iid":2,"merged_at":"2026-02-02T00:00:00Z","labels":["meta/promote"]}]'
  }
  latest_version() { echo "1.0.0-dev.3"; }

  run main
  assert_success
  refute_output --partial "Contradictory"
}
