#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
}

# The hat step reads the review's labels and writes through two forge seams;
# each case stubs both so no forge is needed, and records what would be sent.
hat_step_script() {
  cat <<'SCRIPT'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/agents/sync-hat"
source "$SHELLOPS_DIR/test/helpers/structs.bash"

forge__review_labels() { printf '%s\n' "$CURRENT_LABELS"; }
forge__reconcile_review_labels() {
  printf 'reconcile add=%s remove=%s\n' "$(json_of "$2")" "$(json_of "$3")" >&2
}

@obj hat_group '.name' 'hat'
@obj platform_label '.name' 'platform' '.parent' "$hat_group"
@arr labels "$platform_label"
@obj label_nodes '.nodes' "$labels"
@obj platform_issue '.identifier' 'OPS-1' '.labels' "$label_nodes"
@arr issues "$platform_issue"
@arr no_issues
@obj options '.review_number' '7' '.token' 't'
SCRIPT
}

@test "sync-hat: sync_hat_label adds the issues' hat and takes off the stale one" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["area/cli","hat/unknown"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
sync_hat_label "\$options" "\$issues"
EOF
  assert_success
  assert_output --partial 'reconcile add=["hat/platform"] remove=["hat/unknown"]'
  assert_output --partial 'Set the hat label to hat/platform, taking off hat/unknown.'
}

@test "sync-hat: clear_hat_labels takes every lane label off a promotion and sets none" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["release/stable","hat/unknown"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
clear_hat_labels "\$options"
EOF
  assert_success
  assert_output --partial 'reconcile add=[] remove=["hat/unknown"]'
  assert_output --partial 'A promotion: took off hat/unknown.'
}

@test "sync-hat: clear_hat_labels sends nothing when a promotion has no lane label" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["release/stable"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
clear_hat_labels "\$options"
EOF
  assert_success
  refute_output --partial 'reconcile'
}

@test "sync-hat: sync_hat_label takes off the role/* spelling when it writes the hat" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["area/cli","role/platform"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
sync_hat_label "\$options" "\$issues"
EOF
  assert_success
  assert_output --partial 'reconcile add=["hat/platform"] remove=["role/platform"]'
}

@test "sync-hat: sync_hat_label sends nothing when the label is already right" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["hat/platform"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
sync_hat_label "\$options" "\$issues"
EOF
  assert_success
  refute_output --partial 'reconcile'
  assert_output --partial 'Hat label already hat/platform.'
}

@test "sync-hat: sync_hat_label falls back to hat/unknown when nothing resolved" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["hat/platform"]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
sync_hat_label "\$options" "\$no_issues"
EOF
  assert_success
  assert_output --partial 'reconcile add=["hat/unknown"] remove=["hat/platform"]'
}

@test "sync-hat: main leaves the labels alone without a Linear key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" CURRENT_LABELS='["hat/unknown"]' CI_COMMIT_PULL_REQUEST="7" FORGE_PR_TOKEN="t" \
    bash -euo pipefail <<EOF
unset LINEAR_API_KEY
$(hat_step_script)
main
EOF
  assert_success
  refute_output --partial 'reconcile'
  assert_output --partial 'leaving the hat label alone'
}

@test "sync-hat: main fails when no code review number is available" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset CI_COMMIT_PULL_REQUEST CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_SOURCE_BRANCH_NAME GITHUB_EVENT_PATH GITHUB_ACTIONS
export FORGE_ADMIN_TOKEN="test"
source "$SHELLOPS_DIR/actions/agents/sync-hat"
main
EOF
  assert_failure
  assert_output --partial "No code review number available"
}

@test "sync-hat: sync_hat_label logs and goes on when the forge refuses the change" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='[]' \
    bash -euo pipefail <<EOF
$(hat_step_script)
forge__reconcile_review_labels() { return 1; }
sync_hat_label "\$options" "\$issues"
EOF
  assert_success
  assert_output --partial 'Could not set the hat label to hat/platform.'
}

@test "sync-role: runs sync-hat under the older name" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" FORGE_ADMIN_TOKEN="test" \
    env -u CI_COMMIT_PULL_REQUEST -u CI_MERGE_REQUEST_IID -u GITHUB_EVENT_PATH -u GITHUB_ACTIONS \
    "$SHELLOPS_DIR/actions/agents/sync-role"
  assert_failure
  assert_output --partial "No code review number available"
}
