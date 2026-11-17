#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/labels/apply.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# A repo with two explicitly declared areas (alpha, beta), each rooted at its
# own source path under lib/.
make_two_area_proj() {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "areas": {
  "alpha": { "source": "lib/alpha" },
  "beta":  { "source": "lib/beta" }
} } }
JSON
}

# Env setup lives in helpers (not inline in @tests) so shellcheck does not flag
# the exports as subshell-local (SC2030/SC2031); the same reason setup_proj
# exports PROJ from a function.
set_mr_context() {
  export CI_MERGE_REQUEST_IID="$1"
  # digit-name-check: allow -- GitLab names this variable with the API version
  export CI_API_V4_URL="https://gitlab.example.com/api/v4"
  export CI_PROJECT_ID="3"
  export GITLAB_TOKEN="secret-token"
}

set_mr_context_without_token() {
  export CI_MERGE_REQUEST_IID="$1"
  # digit-name-check: allow -- GitLab names this variable with the API version
  export CI_API_V4_URL="https://gitlab.example.com/api/v4"
  export CI_PROJECT_ID="3"
  unset GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN
}

use_stub_request_log() {
  export STUB_OUT="$TEST_PROJ/request.txt"
}

# Stub the established-area-labels read (its real args are base/project/token,
# which it ignores) so labels__apply never hits the network. alpha/beta/new are
# treated as already defined on the project unless a test overrides this.
stub_established_alpha_beta() {
  __labels__apply__fetch_established_labels() {
    echo '["area/alpha","area/beta","area/new"]'
  }
}

# Serve the labels list from files: page N of the read is page-N.json under
# TEST_PROJ, and every URL read is appended to STUB_OUT.
stub_label_pages() {
  http__request() {
    printf '%s\n' "$2" >> "$STUB_OUT"
    cat "$TEST_PROJ/page-${2##*page=}.json"
  }
}

# Write page $1 of the stubbed labels list, holding $2 labels named
# area/p<page>-<i>.
make_label_page() {
  printf '[%s]\n' "$(seq 0 $(($2 - 1)) | sed "s|.*|{\"name\":\"area/p$1-&\"}|" | paste -sd, -)" \
    > "$TEST_PROJ/page-$1.json"
}

@test "labels__from_areas: maps area names to area/* labels, sorted and unique" {
  run labels__from_areas '["lib","cli"]'
  assert_success
  assert_struct '["area/cli","area/lib"]'
}

@test "labels__from_areas: empty input yields an empty array" {
  run labels__from_areas '[]'
  assert_success
  assert_struct '[]'
}

@test "labels__from_areas: dedupes repeated area names" {
  run labels__from_areas '["lib","lib"]'
  assert_success
  assert_struct '["area/lib"]'
}

@test "fetch_established_labels: reads every page until one comes back short" {
  setup_proj
  use_stub_request_log
  make_label_page 1 100
  make_label_page 2 3
  stub_label_pages

  run __labels__apply__fetch_established_labels "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  labels="$output"
  run count_at "$labels"; assert_output "103"
  run text_at "$labels" '.[102]'; assert_output "area/p2-2"
  run wc -l < "$STUB_OUT"; assert_output "2"
  run sed -n '2p' "$STUB_OUT"
  assert_output "https://gitlab.example.com/api/v4/projects/3/labels?per_page=100&page=2"
}

@test "fetch_established_labels: a full page followed by an empty one reads exactly two pages" {
  setup_proj
  use_stub_request_log
  make_label_page 1 100
  make_label_page 2 0
  stub_label_pages

  run __labels__apply__fetch_established_labels "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  run count_at "$output"; assert_output "100"
  run wc -l < "$STUB_OUT"; assert_output "2"
}

@test "fetch_established_labels: a first page shorter than the page size is the only read" {
  setup_proj
  use_stub_request_log
  make_label_page 1 5
  stub_label_pages

  run __labels__apply__fetch_established_labels "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  run count_at "$output"; assert_output "5"
  run wc -l < "$STUB_OUT"; assert_output "1"
}

@test "fetch_established_labels: keeps only area/* names off the pages" {
  setup_proj
  use_stub_request_log
  echo '[{"name":"area/alpha"},{"name":"type/fix"},{"name":"area/beta"}]' > "$TEST_PROJ/page-1.json"
  stub_label_pages

  run __labels__apply__fetch_established_labels "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/alpha","area/beta"]'
}

@test "fetch_established_labels: a refused page yields an empty array, never a partial list" {
  setup_proj
  use_stub_request_log
  make_label_page 1 100
  http__request() {
    printf '%s\n' "$2" >> "$STUB_OUT"
    case "$2" in
      *page=1) cat "$TEST_PROJ/page-1.json" ;;
      *) return 1 ;;
    esac
  }

  run __labels__apply__fetch_established_labels "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '[]'
  run wc -l < "$STUB_OUT"; assert_output "2"
}

# labels__plan takes changed, added, and the established area/* labels. `add`
# treats a file as added so a touched-but-unmapped file earns area/new; pass
# an explicit added list to model edits/removals (drift).
@test "labels__plan: adds an established touched-area label and removes the rest (incl. area/new)" {
  make_two_area_proj

  run labels__plan '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]' '["area/alpha","area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/alpha"]'
  assert_equal "$(json_at "$output" .remove)" '["area/beta","area/new"]'
}

@test "labels__plan: multiple established areas leave only area/new to remove" {
  make_two_area_proj

  run labels__plan '["lib/alpha/one.sh","lib/beta/two.sh"]' '["lib/alpha/one.sh","lib/beta/two.sh"]' '["area/alpha","area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/alpha","area/beta"]'
  assert_equal "$(json_at "$output" .remove)" '["area/new"]'
}

@test "labels__plan: an unestablished touched-area label falls back to area/new" {
  make_two_area_proj

  # alpha is touched but not yet defined on the project (only beta/new are).
  run labels__plan '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]' '["area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/new"]'
  assert_equal "$(json_at "$output" .remove)" '["area/alpha","area/beta"]'
}

@test "labels__plan: a mix keeps the established label and adds area/new for the rest" {
  make_two_area_proj

  # alpha established, beta not -> add area/alpha precisely + area/new for beta.
  run labels__plan '["lib/alpha/one.sh","lib/beta/two.sh"]' '["lib/alpha/one.sh","lib/beta/two.sh"]' '["area/alpha","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/alpha","area/new"]'
  assert_equal "$(json_at "$output" .remove)" '["area/beta"]'
}

@test "labels__plan: an added unmapped file adds area/new" {
  make_two_area_proj

  run labels__plan '["README.md"]' '["README.md"]' '["area/alpha","area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/new"]'
  assert_equal "$(json_at "$output" .remove)" '["area/alpha","area/beta"]'
}

@test "labels__plan: an edited unmapped file (drift) earns no area/new" {
  make_two_area_proj

  # README.md changed but not added -> mapping drift, not a missing area.
  run labels__plan '["README.md"]' '[]' '["area/alpha","area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '[]'
  assert_equal "$(json_at "$output" .remove)" '["area/alpha","area/beta","area/new"]'
}

@test "labels__plan: an added unmapped file beside an edited mapped file still adds area/new" {
  make_two_area_proj

  # alpha edited (mapped, established); newfile.txt added (unmapped) -> area/new.
  run labels__plan '["lib/alpha/one.sh","newfile.txt"]' '["newfile.txt"]' '["area/alpha","area/beta","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/alpha","area/new"]'
  assert_equal "$(json_at "$output" .remove)" '["area/beta"]'
}

@test "labels__plan: no areas config yields an empty no-op plan" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"

  run labels__plan '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]' '[]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '[]'
  assert_equal "$(json_at "$output" .remove)" '[]'
}

@test "labels__plan: a changed test file maps to its area, not area/new" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "areas": {
  "alpha": { "source": "lib/alpha", "tests": { "unit": ["test/alpha.bats"] } } } } }
JSON

  run labels__plan '["test/alpha.bats"]' '["test/alpha.bats"]' '["area/alpha","area/new"]'
  assert_success
  assert_equal "$(json_at "$output" .add)" '["area/alpha"]'
}

@test "labels__apply: skips gracefully when no MR is in context" {
  make_two_area_proj
  unset CI_MERGE_REQUEST_IID

  run labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "no merge request in context"
}

@test "labels__apply: no-ops (no network) when there is no testing config" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"
  set_mr_context "7"

  __labels__apply__send_request() { echo "UNEXPECTED REQUEST" >&2; return 1; }
  __labels__apply__fetch_established_labels() { echo "UNEXPECTED FETCH" >&2; return 1; }

  run labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "nothing to reconcile"
}

@test "labels__apply: an unmapped diff adds area/new and removes stale area labels" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log
  stub_established_alpha_beta

  __labels__apply__send_request() {
    printf '%s\n%s\n' "$5" "$6" > "$STUB_OUT"
  }

  labels__apply '["README.md"]' '["README.md"]'

  run sed -n '1p' "$STUB_OUT"; assert_output "area/new"
  run sed -n '2p' "$STUB_OUT"; assert_output "area/alpha,area/beta"
}

@test "labels__apply: sends add/remove sets to the MR endpoint" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log
  stub_established_alpha_beta

  __labels__apply__send_request() {
    printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$1" "$2" "$3" "$4" "$5" "$6" > "$STUB_OUT"
  }

  labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'

  run sed -n '1p' "$STUB_OUT"; assert_output "https://gitlab.example.com/api/v4"
  run sed -n '2p' "$STUB_OUT"; assert_output "3"
  run sed -n '3p' "$STUB_OUT"; assert_output "42"
  run sed -n '4p' "$STUB_OUT"; assert_output "secret-token"
  run sed -n '5p' "$STUB_OUT"; assert_output "area/alpha"
  run sed -n '6p' "$STUB_OUT"; assert_output "area/beta,area/new"
}

@test "labels__apply: an unestablished touched area is created on the project and applied" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log
  # Only beta/new are defined on the project; alpha is brand new.
  __labels__apply__fetch_established_labels() { echo '["area/beta","area/new"]'; }
  __labels__establish__send_create() {
    json_of "$4" > "$TEST_PROJ/created.json"
  }

  __labels__apply__send_request() {
    printf '%s\n%s\n' "$5" "$6" > "$STUB_OUT"
  }

  labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'

  run text_at "$(cat "$TEST_PROJ/created.json")" .name; assert_output "area/alpha"
  run sed -n '1p' "$STUB_OUT"; assert_output "area/alpha"
  run sed -n '2p' "$STUB_OUT"; assert_output "area/beta,area/new"
}

@test "labels__apply: an unestablished touched area whose create fails falls back to area/new on the MR" {
  make_two_area_proj
  set_mr_context "42"
  use_stub_request_log
  __labels__apply__fetch_established_labels() { echo '["area/beta","area/new"]'; }
  __labels__establish__send_create() { return 1; }

  __labels__apply__send_request() {
    printf '%s\n%s\n' "$5" "$6" > "$STUB_OUT"
  }

  labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'

  run sed -n '1p' "$STUB_OUT"; assert_output "area/new"
  run sed -n '2p' "$STUB_OUT"; assert_output "area/alpha,area/beta"
}

@test "labels__apply: errors when a token is missing but labels are due" {
  make_two_area_proj
  set_mr_context_without_token "42"

  run labels__apply '["lib/alpha/one.sh"]' '["lib/alpha/one.sh"]'
  assert_failure
  assert_output --partial "cannot apply labels"
}
