#!/usr/bin/env bats
# Tests stub library functions (versions__latest_version, versions__nearest_tag_date,
# forge__merged_reviews_since, ...) so the planner runs in isolation.
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/cli/plan-version"

  # The main-side planner anchors on the last tag and aggregates the labels of
  # every code review merged since. Stub the git/forge edges so no real tag
  # lookup or network call happens.
  versions__latest_version() { echo "0.0.8"; }
  versions__nearest_tag_date() { echo "2026-01-01T00:00:00Z"; }
  __bump__tag_exists() { @false __bump__tag_exists__out; println "$__bump__tag_exists__out"; }

  # Level with the last tag, so the manifest is not ahead and planning proceeds
  # from labels, on the dev channel the silent manifest gives. Tests of the
  # precedence rule and of the stable channel override this.
  stub_manifest "0.0.8"

  # No code review in context by default, so planning falls through to the
  # merged-review source. Tests of the review-time path override this.
  forge__current_review() { printf '%s\n' ""; }

  export CI_DEFAULT_BRANCH="main"
}

teardown() {
  unset CI_DEFAULT_BRANCH
}

# The manifest as the planner reads it: latest at $1, default-channel $2,
# auto-promote-until $3, the first two defaulting to dev and the last to
# stable, as a silent manifest does.
stub_manifest() {
  STUB_LATEST="$1"
  STUB_CHANNEL="${2:-dev}"
  STUB_UNTIL="${3:-stable}"
  manifest__present() { @true __manifest__present__out; println "$__manifest__present__out"; }
  manifest__get() {
    case "$1" in
      latest) echo "$STUB_LATEST" ;;
      bump__default_channel) echo "$STUB_CHANNEL" ;;
      bump__auto_promote_until) echo "$STUB_UNTIL" ;;
      version_format) echo increment ;;
    esac
  }
}

# Stub the merged-code-review source to return one feature code review.
stub_one_feature_review() {
  forge__merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["type/feature"]}]'
  }
}

@test "main: prints the computed version to stdout and writes no manifest" {
  stub_one_feature_review

  # --separate-stderr keeps the bare version on $output; the human log lines
  # (Planned version: ...) go to $stderr.
  run --separate-stderr main
  assert_success
  assert_output "0.1.0-dev.1"
}

@test "main: a silent manifest plans the dev channel, and says so in the log" {
  stub_one_feature_review

  run main
  assert_success
  assert_output --partial "default channel: dev"
}

@test "main: a manifest declaring stable plans the clean version" {
  stub_manifest "0.0.8" stable
  stub_one_feature_review

  run --separate-stderr main
  assert_success
  assert_output "0.1.0"
}

@test "main: the log names the last rung the pipeline mints by itself" {
  stub_manifest "0.0.8" dev rc
  stub_one_feature_review

  run main
  assert_success
  assert_output --partial "auto-promote-until: rc"
}

@test "main: a silent manifest logs auto-promote-until at stable, every rung the pipeline's" {
  stub_one_feature_review

  run main
  assert_success
  assert_output --partial "auto-promote-until: stable"
}

@test "main: a manifest declaring a rung the ladder does not climb is a hard error" {
  stub_manifest "0.0.8" dev nightly
  stub_one_feature_review

  run main
  assert_failure 1
  assert_output --partial "auto-promote-until must be false, dev, alpha, beta, rc or stable, not 'nightly'"
}

@test "main: a manifest declaring a channel it may not is a hard error" {
  stub_manifest "0.0.8" beta
  stub_one_feature_review

  run main
  assert_failure 1
  assert_output --partial "default-channel must be dev or stable, not 'beta'"
}

@test "main: no merged code-review labels is a no-op (exit 0, no version printed)" {
  forge__merged_reviews_since() { echo '[]'; }

  run --separate-stderr main
  assert_success
  assert_output ""
}

@test "main: contradictory release labels across code reviews is a hard error" {
  forge__merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["release/promote"]},{"iid":2,"merged_at":"2026-02-02T00:00:00Z","labels":["release/stable"]}]'
  }

  run main
  assert_failure 1
  assert_output --partial "Contradictory"
}

@test "main: repeated release/promote across code reviews does not false-conflict" {
  forge__merged_reviews_since() {
    echo '[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["release/promote","type/feature"]},{"iid":2,"merged_at":"2026-02-02T00:00:00Z","labels":["release/promote"]}]'
  }
  versions__latest_version() { echo "1.0.0-dev.3"; }

  run main
  assert_success
  refute_output --partial "Contradictory"
}

# Fails loudly if the merged-code-review path is taken, so the --labels tests
# prove they never reach the forge.
refuse_merged_reviews() {
  forge__merged_reviews_since() {
    echo "forge__merged_reviews_since should not be called" >&2
    return 1
  }
}

@test "main: --labels plans from the supplied labels without querying the forge" {
  refuse_merged_reviews

  run --separate-stderr main --labels "type/feature"
  assert_success
  assert_output "0.1.0-dev.1"
}

@test "main: --labels takes a comma-separated set" {
  refuse_merged_reviews

  run --separate-stderr main --labels "type/chore,release/experimental"
  assert_success
  assert_output "0.0.9-dev.1"
}

@test "main: --labels still rejects contradictory channel labels" {
  refuse_merged_reviews

  run main --labels "release/promote,release/stable"
  assert_failure 1
  assert_output --partial "Contradictory"
}

@test "main: a manifest ahead of the last tag is taken verbatim, not bumped again" {
  refuse_merged_reviews
  stub_manifest "0.9.0"

  run --separate-stderr main --labels "type/feature"
  assert_success
  assert_output "0.9.0"
}

@test "main: a manifest behind the last tag does not lower the plan" {
  stub_manifest "0.0.1"
  stub_one_feature_review

  run --separate-stderr main
  assert_success
  assert_output "0.1.0-dev.1"
}

# Put a code review in context carrying the given labels.
stub_review_under_ci() {
  REVIEW_LABELS="$1"
  forge__current_review() { printf '%s\n' "42"; }
  forge__review_labels() { echo "$REVIEW_LABELS"; }
}

@test "main: plans from the review under CI without querying the forge" {
  refuse_merged_reviews
  stub_review_under_ci '["type/feature"]'

  run --separate-stderr main
  assert_success
  assert_output "0.1.0-dev.1"
}

@test "main: a review carrying no labels plans nothing and does not fall through" {
  refuse_merged_reviews
  stub_review_under_ci '[]'

  run --separate-stderr main
  assert_success
  assert_output ""
}

@test "main: --labels overrides the labels of the review under CI" {
  refuse_merged_reviews
  stub_review_under_ci '["type/breaking"]'

  run --separate-stderr main --labels "type/feature"
  assert_success
  assert_output "0.1.0-dev.1"
}
