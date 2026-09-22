#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  # shellcheck source=../actions/blizz/triage
  source "$SHELLOPS_DIR/actions/blizz/triage"
}

@test "triage: dry-run completes with HTTP mock (no network)" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-empty.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
main --dry-run --limit 2
EOF
  assert_success
  assert_output --partial "No teams to triage"
  assert_output --partial "DRY RUN"
  assert_output --partial "batch prompt for 0 issue"
}

@test "triage (gitlab): dry-run one eligible project (manifest opt-in)" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-gitlab-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
# 1: GitLab GraphQL group.projects (paginated) → one project, hasNextPage=false
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/gitlab-org-projects-one.json"
# 2: GitLab REST raw manifest.json fetch
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
# 3-5: Linear teams / labels / issues (linear API is forge-agnostic)
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-empty.json"
main --dry-run --limit 2
http_mock_request_log
EOF
  assert_success
  assert_output --partial "Found 1 eligible repo"
  assert_output --partial "batch prompt for 0 issue"
  # GitLab raw-file endpoint must have been hit, not Forgejo's.
  assert_output --partial "/api/v4/projects/creature-workshop%2Frepo-one/repository/files/manifest.json/raw"
}

@test "triage: dry-run one eligible repo (manifest opt-in)" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-empty.json"
main --dry-run --limit 2
EOF
  assert_success
  assert_output --partial "Found 1 eligible repo"
  assert_output --partial "batch prompt for 0 issue"
}

@test "triage: dry-run with issues (--limit 1) prints batch prompt" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-one.json"
main --dry-run --limit 1
EOF
  assert_success
  assert_output --partial "batch prompt for 1 issue"
  assert_output --partial "KTEST-42"
  assert_output --partial "Triage these 1 Linear issues"
}

@test "triage: creates missing blizz/candidate label then dry-run" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-empty.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-missing-candidate.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-label-create-candidate.json"
main --dry-run --limit 2
EOF
  assert_success
  assert_output --partial "Created label: blizz/candidate"
}

@test "triage: paginated issues collects both pages" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page1.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page2.json"
main --dry-run --limit 10
EOF
  assert_success
  assert_output --partial "KTEST-10"
  assert_output --partial "KTEST-20"
  assert_output --partial "batch prompt for 2 issue"
}

@test "triage: missing key in batch triggers followup recovery" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'INNEREOF'
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
export CURSOR_AGENT_API_KEY="test-cursor-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

__followup_called=false
invoke_agent() {
  echo '{"KTEST-20":{"target_repo":"repo-one","suggested_labels":[],"changelog_summary":"test","agentic_confidence":80,"agentic_rationale":"test","blizz_disposition":"candidate","blizz_disposition_rationale":"test"}}'
}
followup_agent() {
  __followup_called=true
  echo '{"KTEST-10":{"target_repo":"repo-one","suggested_labels":[],"changelog_summary":"test","agentic_confidence":70,"agentic_rationale":"test","blizz_disposition":"no-thanks","blizz_disposition_rationale":"test"}}'
}
apply_result() {
  local issue="$1" agent_result="$2"
  log "Applied $(@get "$issue" '.identifier') -> $(@get "$agent_result" '.blizz_disposition')"
}
__triage_dispose_active_agent() { true; }

http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page1.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page2.json"
main --limit 10 2>&1
INNEREOF
  assert_success
  assert_output --partial "missing 1 issue"
  assert_output --partial "Applied KTEST-10 -> no-thanks"
  assert_output --partial "Applied KTEST-20 -> candidate"
  assert_output --partial "Triage complete: 2 issue(s) processed"
}

@test "triage: apply_result failure does not abort batch" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'INNEREOF'
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear-mock"
export FORGE_ADMIN_TOKEN="test-forgejo-mock"
export CURSOR_AGENT_API_KEY="test-cursor-mock"
source "$SHELLOPS_DIR/actions/blizz/triage"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

invoke_agent() {
  echo '{"KTEST-10":{"target_repo":"repo-one","suggested_labels":[],"changelog_summary":"test","agentic_confidence":80,"agentic_rationale":"test","blizz_disposition":"candidate","blizz_disposition_rationale":"test"},"KTEST-20":{"target_repo":"repo-one","suggested_labels":[],"changelog_summary":"test","agentic_confidence":70,"agentic_rationale":"test","blizz_disposition":"no-thanks","blizz_disposition_rationale":"test"}}'
}
apply_result() {
  local issue="$1" agent_result="$2"
  local id
  id="$(@get "$issue" '.identifier')"
  if [[ "$id" == "KTEST-10" ]]; then
    return 1
  fi
  log "Applied $id"
}
__triage_dispose_active_agent() { true; }

http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-org-repos-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-teams.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-labels-page.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page1.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/triage/linear-issues-page2.json"
main --limit 10 2>&1
INNEREOF
  assert_success
  assert_output --partial "Failed to apply result for KTEST-10"
  assert_output --partial "Applied KTEST-20"
  assert_output --partial "Triage complete: 2 issue(s) processed"
}

@test "main: --help exits 0" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
main --help
EOF
  assert_success
  assert_output --partial "Blizz auto-triage"
  assert_output --partial "--dry-run"
}

@test "main: unknown flag" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" \
    LINEAR_API_KEY=x FORGE_ADMIN_TOKEN=x CURSOR_AGENT_API_KEY=x \
    bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
main --not-a-real-flag 2>&1
EOF
  assert_failure
  assert_output --partial "Unknown option"
}

@test "parse_args: --limit updates ARG_LIMIT" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
ARG_DRY_RUN=false
ARG_LIMIT=50
parse_args --limit 3
printf '%s\n' "$ARG_LIMIT"
EOF
  assert_success
  assert_output "3"
}

@test "parse_args: --limit without value fails" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
parse_args --limit 2>&1
EOF
  assert_failure
  assert_output --partial "Missing value"
}

@test "validate_env: LINEAR_API_KEY required" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" \
    FORGE_ADMIN_TOKEN=x bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
unset LINEAR_API_KEY
main --dry-run 2>&1
EOF
  assert_failure
  assert_output --partial "LINEAR_API_KEY"
}

@test "validate_env: FORGE_ADMIN_TOKEN required" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" \
    LINEAR_API_KEY=x bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
unset FORGE_ADMIN_TOKEN
main --dry-run 2>&1
EOF
  assert_failure
  assert_output --partial "FORGE_ADMIN_TOKEN"
}

@test "validate_env: CURSOR_AGENT_API_KEY required when not dry-run" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" \
    LINEAR_API_KEY=x FORGE_ADMIN_TOKEN=x bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/actions/blizz/triage"
unset CURSOR_AGENT_API_KEY
main 2>&1
EOF
  assert_failure
  assert_output --partial "CURSOR_AGENT_API_KEY"
}

@test "build_repo_entry: maps manifest fields" {
  local manifest
  manifest="$(cat "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-one.json")"
  run build_repo_entry "repo-one" "$manifest"
  assert_success
  # Legacy ".labels.area" repo: areas pass through unchanged.
  run jq -e '.name == "repo-one" and .linear_team == "MOCK" and .areas.lib == "Library code"' <<< "$output"
  assert_success
}

@test "build_repo_entry: derives areas from the testing block when present" {
  local manifest
  manifest="$(cat "$TEST_DIR/fixtures/triage/forgejo-manifest-repo-testing.json")"
  run build_repo_entry "repo-testing" "$manifest"
  assert_success
  # The testing block wins over legacy ".labels.area": areas are the flattened,
  # dotted-name set from areas__compute_areas (a dotted key cannot come from legacy),
  # and the stale legacy area is absent.
  run jq -e '
    .areas.lib == "Source: lib"
    and .areas["lib.testing"] == "Source: lib/testing"
    and .areas.cli == "Source: cli"
    and (.areas | has("legacy") | not)
  ' <<< "$output"
  assert_success
}

@test "__triage__normalize_linear_team: array uses first element" {
  run __triage__normalize_linear_team '{"linear-team":["KAI","OTHER"]}'
  assert_output 'KAI'
}

@test "__triage__normalize_linear_team: empty object yields empty" {
  run __triage__normalize_linear_team '{}'
  assert_output ''
}

@test "build_needed_label_names: repo names and blizz labels" {
  local base
  base="$(load_base_labels)"
  run build_needed_label_names '[{"name":"repo-a"}]' "$base"
  assert_success
  run jq -e 'index("repo-a") != null and index("blizz/candidate") != null' <<< "$output"
  assert_success
}

@test "__triage__scalar_field: string value (manifest linear-team)" {
  run __triage__scalar_field '{"linear-team":"kaitos"}' 'linear-team'
  assert_output 'kaitos'
}

@test "__triage__scalar_field: array takes first element" {
  run __triage__scalar_field '{"linear-team":["kaitos","other"]}' 'linear-team'
  assert_output 'kaitos'
}

@test "__triage__object_keys_prefixed: builds blizz label names" {
  run __triage__object_keys_prefixed '{"x":1,"y":2}' 'p/'
  assert_success
  assert_output '["p/x","p/y"]'
}
