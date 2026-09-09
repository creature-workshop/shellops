#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  unset CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_LABELS CI_MERGE_REQUEST_SOURCE_BRANCH_NAME
}

# The role step reads the review's labels and writes through two forge seams;
# each case stubs both so no forge is needed, and records what would be sent.
role_step_script() {
  cat <<'SCRIPT'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/agents/sync-role"

forge_review_labels() { printf '%s\n' "$CURRENT_LABELS"; }
forge_reconcile_review_labels() {
  printf 'reconcile add=%s remove=%s\n' "$(@compact "$2")" "$(@compact "$3")" >&2
}

platform_issue="$(@obj '.identifier' 'OPS-1' '.labels' "$(@obj '.nodes' "$(@arr "$(@obj '.name' 'platform' '.parent' "$(@obj '.name' 'role')")")")")"
issues="$(@push "$(@arr)" "$platform_issue")"
SCRIPT
}

@test "sync-role: sync_role_label adds the issues' role and takes off the stale one" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["area/cli","role/unknown"]' \
    bash -euo pipefail <<EOF
$(role_step_script)
sync_role_label "\$(@obj '.review_number' '7' '.token' 't')" "\$issues"
EOF
  assert_success
  assert_output --partial 'reconcile add=["role/platform"] remove=["role/unknown"]'
  assert_output --partial 'Set the role label to role/platform, taking off role/unknown.'
}

@test "sync-role: sync_role_label sends nothing when the label is already right" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["role/platform"]' \
    bash -euo pipefail <<EOF
$(role_step_script)
sync_role_label "\$(@obj '.review_number' '7' '.token' 't')" "\$issues"
EOF
  assert_success
  refute_output --partial 'reconcile'
  assert_output --partial 'Role label already role/platform.'
}

@test "sync-role: sync_role_label falls back to role/unknown when nothing resolved" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='["role/platform"]' \
    bash -euo pipefail <<EOF
$(role_step_script)
sync_role_label "\$(@obj '.review_number' '7' '.token' 't')" "\$(@arr)"
EOF
  assert_success
  assert_output --partial 'reconcile add=["role/unknown"] remove=["role/platform"]'
}

@test "sync-role: main leaves the labels alone without a Linear key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" CURRENT_LABELS='["role/unknown"]' CI_COMMIT_PULL_REQUEST="7" FORGE_PR_TOKEN="t" \
    bash -euo pipefail <<EOF
unset LINEAR_API_KEY
$(role_step_script)
main
EOF
  assert_success
  refute_output --partial 'reconcile'
  assert_output --partial 'leaving the role label alone'
}

@test "sync-role: main fails when no code review number is available" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset CI_COMMIT_PULL_REQUEST CI_MERGE_REQUEST_IID CI_MERGE_REQUEST_SOURCE_BRANCH_NAME GITHUB_EVENT_PATH GITHUB_ACTIONS
export FORGE_ADMIN_TOKEN="test"
source "$SHELLOPS_DIR/actions/agents/sync-role"
main
EOF
  assert_failure
  assert_output --partial "No code review number available"
}

@test "sync-role: sync_role_label logs and goes on when the forge refuses the change" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" LINEAR_API_KEY="lin-xxx" CURRENT_LABELS='[]' \
    bash -euo pipefail <<EOF
$(role_step_script)
forge_reconcile_review_labels() { return 1; }
sync_role_label "\$(@obj '.review_number' '7' '.token' 't')" "\$issues"
EOF
  assert_success
  assert_output --partial 'Could not set the role label to role/platform.'
}
