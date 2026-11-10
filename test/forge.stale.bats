#!/usr/bin/env bats
# Covers forge__stale__reason's judgement over the facts the forge answers with;
# the GitLab ops that answer them are covered in test/gitlab.api.bats.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash

  export SHELLOPS_FORGE=gitlab
  import "$SHELLOPS_DIR/lib/forge/stale.sh"
  forge__load_adaptor gitlab

  OPTIONS='{"token":"x"}'

  # The run under judgement: a landing run of merge request 398, rebased onto
  # base1, listed as pipeline 4250. Each test moves the forge's answers from
  # the fresh state below.
  gitlab_current_run() {
    printf '%s\n' '{"pipeline_id":4250,"sha":"abc","ref":"refs/merge-requests/398/head","review_number":398,"base_sha":"base1","landing":true}'
  }
  gitlab_get_review() {
    printf '%s\n' '{"iid":"398","state":"opened","sha":"abc","base":"main"}'
  }
  gitlab_branch_head() {
    printf 'base1\n'
  }
  gitlab_running_runs() {
    printf '%s\n' '[{"id":"4250"}]'
  }
  gitlab_cancel_run() {
    printf 'cancelled %s\n' "$2"
  }
}

@test "forge__stale__reason: a fresh run has no reason" {
  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: a merged merge request makes the run closed" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"merged","sha":"abc","base":"main"}'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "closed"
}

@test "forge__stale__reason: Forgejo's open state counts as open too" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"open","sha":"abc","base":"main"}'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: a merge request whose head moved makes the run superseded" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"opened","sha":"newer","base":"main"}'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "superseded"
}

@test "forge__stale__reason: a forge that reports no head cannot supersede" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"opened","base":"main"}'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: a landing run whose target moved is base-moved" {
  gitlab_branch_head() { printf 'base2\n'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "base-moved"
}

@test "forge__stale__reason: the target is read by the merge request's base branch" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"opened","sha":"abc","base":"release/1.x"}'; }
  gitlab_branch_head() { printf '%s\n' "asked-for:$2"; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "base-moved"
}

@test "forge__stale__reason: a review run is not base-moved when its target moves" {
  gitlab_current_run() {
    printf '%s\n' '{"pipeline_id":4250,"sha":"abc","ref":"refs/merge-requests/398/head","review_number":398,"base_sha":"base1","landing":false}'
  }
  gitlab_branch_head() { printf 'base2\n'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: an older run of the same commit makes a review run the duplicate" {
  gitlab_current_run() {
    printf '%s\n' '{"pipeline_id":4250,"sha":"abc","ref":"refs/merge-requests/398/head","review_number":398,"base_sha":"base1","landing":false}'
  }
  gitlab_running_runs() { printf '%s\n' '[{"id":"4248"},{"id":"4250"}]'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "duplicate"
}

@test "forge__stale__reason: a landing run is never the duplicate of an older run on its commit" {
  gitlab_running_runs() { printf '%s\n' '[{"id":"4248"},{"id":"4250"}]'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: a younger run of the same commit leaves this one fresh" {
  gitlab_running_runs() { printf '%s\n' '[{"id":"4250"},{"id":"4251"}]'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output ""
}

@test "forge__stale__reason: the runs are listed for this run's ref and commit" {
  gitlab_running_runs() { printf '%s\n' "$2 $3" >&2; printf '[]\n'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output --partial "refs/merge-requests/398/head abc"
}

@test "forge__stale__reason: a run on main can only be a duplicate" {
  gitlab_current_run() {
    printf '%s\n' '{"pipeline_id":4254,"sha":"def","ref":"main","review_number":"","base_sha":"","landing":false}'
  }
  gitlab_get_review() { echo "asked about a merge request" >&2; return 1; }
  gitlab_running_runs() { printf '%s\n' '[{"id":"4253"}]'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "duplicate"
}

@test "forge__stale__reason: closed wins over superseded when both hold" {
  gitlab_get_review() { printf '%s\n' '{"iid":"398","state":"closed","sha":"newer","base":"main"}'; }

  run forge__stale__reason "$OPTIONS"
  assert_success
  assert_output "closed"
}

@test "forge__stale__REASON: the reasons, in the order they are judged" {
  run printing @enum_values forge__stale__REASON
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '["closed","superseded","base-moved","duplicate"]'
}

@test "forge__stale__reason: a merge request the forge cannot answer for is no verdict" {
  gitlab_get_review() { return 1; }

  run forge__stale__reason "$OPTIONS"
  assert_failure
}

@test "forge__stale__reason: a target branch the forge cannot read is no verdict" {
  gitlab_branch_head() { return 1; }

  run forge__stale__reason "$OPTIONS"
  assert_failure
}

@test "forge__stale__reason: runs the forge cannot list are no verdict" {
  gitlab_running_runs() { return 1; }

  run forge__stale__reason "$OPTIONS"
  assert_failure
}

@test "forge__stale__cancel_current: cancels the run the job belongs to" {
  run forge__stale__cancel_current "$OPTIONS"
  assert_success
  assert_output "cancelled 4250"
}
