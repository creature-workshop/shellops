#!/usr/bin/env bats
# Covers forge__wait_for_run: the looks it takes at a forge's answer until the
# run on a commit is settled, the grace it gives a commit with no run yet, the
# timeout and what it says, and that the forge the options name is the one
# asked, loaded on demand when it is not the active one.
#
# The facade resolves its backend once at import time, so each case runs in a
# child shell. A forge's answers are queued in a file, one per look, since the
# stub runs inside a command substitution and could not pop an in-memory queue.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  QUEUE="$BATS_TEST_TMPDIR/answers"
  : > "$QUEUE"
}

# Queues one answer of <forge>_run_status per argument.
answers() {
  printf '%s\n' "$@" >> "$QUEUE"
}

carried() { printf '{"carried":true,"state":"%s","url":"%s"}' "$1" "${2:-}"; }
absent()  { printf '{"carried":false,"state":"","url":""}'; }

# Imports the facade with gitlab active, stubs $1_run_status to pop the queue,
# stubs sleep to log its argument, and runs forge__wait_for_run with options $2.
wait_on() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab QUEUE="$QUEUE" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
sleep() { echo "sleep \$1" >&2; }
$1_run_status() {
  answer="\$(head -n1 "\$QUEUE")"
  tail -n +2 "\$QUEUE" > "\$QUEUE.rest" && mv "\$QUEUE.rest" "\$QUEUE"
  [ -n "\$answer" ] || { echo "no answer queued" >&2; return 1; }
  printf '%s\n' "\$answer"
}
forge__wait_for_run '$2'
EOF
}

opts() {
  @obj __opts__out .forge "$1" .owner a .repo b .sha abc .timeout_seconds 60 .interval_seconds 10 .grace_seconds 20 .token ''
  json_of "$__opts__out"
}

@test "forge__wait_for_run: waits through the mirror's delay and the run, then prints the outcome" {
  answers "$(absent)" "$(carried pending)" "$(carried success https://x/run/1)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","url":"https://x/run/1"}'
  grep -q "^sleep 10$" <<< "$stderr"
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 2 ]
}

@test "forge__wait_for_run: a failed run settles the answer at once" {
  answers "$(carried failure https://x/run/2)" "$(carried success)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"failure","url":"https://x/run/2"}'
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 0 ]
}

@test "forge__wait_for_run: no run is the answer only once the grace has passed" {
  # grace 20s at 10s looks: the second look showing no run settles it.
  answers "$(carried none)" "$(carried none)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"none","url":""}'
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 1 ]
}

@test "forge__wait_for_run: a run that appears inside the grace is waited on" {
  answers "$(carried none)" "$(carried pending)" "$(carried success https://x/run/3)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","url":"https://x/run/3"}'
}

@test "forge__wait_for_run: looks before the forge holds the commit do not count toward the grace" {
  answers "$(absent)" "$(absent)" "$(absent)" "$(carried none)" "$(carried pending)" "$(carried success)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","url":""}'
}

@test "forge__wait_for_run: a timeout while the forge does not hold the commit says so" {
  answers "$(absent)" "$(absent)" "$(absent)" "$(absent)" "$(absent)" "$(absent)" "$(absent)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_failure
  grep -q "Timed out after 60s waiting for gitlab to finish its run on abc: it does not hold the commit" <<< "$stderr"
  # 60s at 10s looks is six looks and five sleeps; the seventh answer is never read.
  [ "$(grep -c '^sleep' <<< "$stderr")" -eq 5 ]
}

@test "forge__wait_for_run: a timeout while the run is going says so" {
  answers "$(absent)" "$(carried pending)" "$(carried pending)" "$(carried pending)" "$(carried pending)" "$(carried pending)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_failure
  grep -q "waiting for gitlab to finish its run on abc: its run has not finished" <<< "$stderr"
}

@test "forge__wait_for_run: a timeout with no run in sight says so" {
  answers "$(absent)" "$(absent)" "$(absent)" "$(absent)" "$(absent)" "$(carried none)"

  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_failure
  grep -q "waiting for gitlab to finish its run on abc: it shows no run" <<< "$stderr"
}

@test "forge__wait_for_run: a forge that cannot be asked fails the wait" {
  run --separate-stderr wait_on gitlab "$(opts gitlab)"
  assert_failure
  grep -q "no answer queued" <<< "$stderr"
}

@test "forge__wait_for_run: asks the forge the options name, not the active one" {
  answers "$(carried success https://github/run)"

  run --separate-stderr wait_on github "$(opts github)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","url":"https://github/run"}'
}

@test "forge__wait_for_run: with no forge named it asks the active one" {
  answers "$(carried success)"

  run --separate-stderr wait_on gitlab "$(struct_without "$(opts gitlab)" . forge)"
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","url":""}'
}

@test "forge__wait_for_run: refuses a forge it does not know" {
  run --separate-stderr wait_on gitlab "$(opts bitbucket)"
  assert_failure
  grep -q "Unknown forge 'bitbucket'" <<< "$stderr"
}

@test "forge__wait_for_run: loads an adaptor that is not the active one on demand" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
command -v github_run_status >/dev/null && echo "github loaded early" || echo "github not loaded"
forge__load_adaptor github
command -v github_run_status >/dev/null && echo "github loaded" || echo "github still missing"
EOF
  assert_success
  assert_output $'github not loaded\ngithub loaded'
}

@test "forge__wait_for_run: reaches a forge that is not the active one through its own adaptor" {
  # gitlab is active; github answers through the real adaptor over a stubbed
  # transport. The adaptor is loaded ahead of the stub, since loading it
  # brings the real transport back with it.
  run --separate-stderr env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/github/api.sh"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
sleep() { :; }
http_mock_enqueue_error 422 '{"message":"No commit found for SHA: abc"}'
http_mock_enqueue '{"sha":"abc"}'
http_mock_enqueue '{"total_count":1,"workflow_runs":[{"status":"completed","conclusion":"success","html_url":"https://github.com/a/b/actions/runs/1"}]}'
@to_json __shown "$(forge__wait_for_run '{"forge":"github","owner":"a","repo":"b","sha":"abc","timeout_seconds":60,"interval_seconds":10,"grace_seconds":20,"token":"t"}')"; println "$__shown"
http_mock_request_log
EOF
  assert_success
  assert_line '{"state":"success","url":"https://github.com/a/b/actions/runs/1"}'
  assert_line "GET https://api.github.com/repos/a/b/commits/abc"
  assert_line "GET https://api.github.com/repos/a/b/actions/runs?head_sha=abc&per_page=100"
  [ "$(grep -c '^GET' <<< "$output")" -eq 3 ]
}

@test "forge__new_run_options: carries the forge, the commit, the three durations and the token" {
  run --separate-stderr env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
@without shown "$(forge__new_run_options)" owner repo; @to_json shown "$shown"; println "$shown"
EOF
  assert_success
  assert_struct '{"forge":"","host":"","sha":"","timeout_seconds":1800,"interval_seconds":15,"grace_seconds":120,"token":""}'
}

@test "forge__base__polls: rounds the looks up and never gives fewer than one" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
forge__base__polls 100 15
forge__base__polls 30 15
forge__base__polls 0 15
EOF
  assert_success
  assert_output $'7\n2\n1'
}

@test "forge facade: every adaptor answers run_status once loaded" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
for backend in gitlab forgejo github; do
  forge__load_adaptor "$backend"
  command -v "${backend}_run_status" >/dev/null && echo "$backend: yes"
done
EOF
  assert_success
  assert_output $'gitlab: yes\nforgejo: yes\ngithub: yes'
}
