#!/usr/bin/env bats
# Covers the intake CLI end to end through the intake kind and its linear
# plugin: what it refuses before it reaches the tracker, the plan that
# announces and writes nothing, the apply that creates and records the id
# and the generated address in the lock, the second apply that finds the
# intake by that id and leaves it, the update when a found intake drifted,
# and the adoption of an intake whose id the declaration names. Linear is
# stubbed at its library's functions, beneath the plugin.
#
# SC2016: the single-quoted $-expressions are for the child shell.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash

  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER/.ops/config"
  LOG="$BATS_TEST_TMPDIR/log"
  : > "$LOG"
  export OWNER LOG
}

declare_intake() {
  cat > "$OWNER/.ops/config/intake.yaml" <<EOT
intakes:
  - address: docs@example.com
    team: ASK
    template: Docs feedback
$1
EOT
}

# Runs the CLI's main in a child shell with linear's library stubbed by $1
# and LINEAR_API_KEY set unless KEYLESS says otherwise; the remaining
# arguments are the CLI's. $0 is not the script's own name, so sourcing
# defines main without running it, and the stubs are in place before main
# is called.
intake() {
  local stubs="$1"
  shift
  with_key bash -c '
source "$SHELLOPS_DIR/cli/intake"
'"$stubs"'
main "$@"
' intake-under-test "$@"
}

with_key() {
  if [ "${KEYLESS-0}" = 1 ]; then
    env -u LINEAR_API_KEY SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$OWNER" LOG="$LOG" "$@"
  else
    env LINEAR_API_KEY=lin_x SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$OWNER" LOG="$LOG" "$@"
  fi
}

# The team carries one template; a get answers an intake that matches the
# declaration; create and update record their input and answer an intake.
STUBS='
linear__intake__team() { @obj __linear__intake__team__value ".id" "tpl-1" ".name" "Docs feedback"; @arr __linear__intake__team__nodes "$__linear__intake__team__value"; @obj __linear__intake__team__templates ".nodes" "$__linear__intake__team__nodes"; printf "team %s\n" "$1" >> "$LOG"; @obj __linear__intake__team__out ".id" "team-1" ".key" "$1" ".templates" "$__linear__intake__team__templates"; println "$__linear__intake__team__out"; }
linear__intake__get() { @obj __linear__intake__get__value ".id" "team-1"; @obj __linear__intake__get__first ".id" "tpl-1"; printf "get %s\n" "$1" >> "$LOG"; @obj __linear__intake__get__out ".id" "$1" ".address" "abc@intake.linear.app" ".enabled" true ".forwardingEmailAddress" "docs@example.com" ".repliesEnabled" true ".team" "$__linear__intake__get__value" ".template" "$__linear__intake__get__first"; println "$__linear__intake__get__out"; }
linear__intake__create() { printf "create %s\n" "$(@to_json __logged "$1"; println "$__logged")" >> "$LOG"; @obj __linear__intake__create__out ".id" "in-1" ".address" "abc@intake.linear.app"; println "$__linear__intake__create__out"; }
linear__intake__update() { printf "update %s %s\n" "$1" "$(@to_json __logged "$2"; println "$__logged")" >> "$LOG"; @obj __linear__intake__update__out ".id" "$1" ".address" "abc@intake.linear.app"; println "$__linear__intake__update__out"; }
'

@test "intake: refuses without LINEAR_API_KEY, before reaching Linear" {
  declare_intake ""
  KEYLESS=1 run intake "$STUBS"
  assert_failure
  assert_output --partial 'LINEAR_API_KEY is not set'
  run cat "$LOG"
  assert_output ""
}

@test "intake: refuses when the repository declares no intakes" {
  run intake "$STUBS"
  assert_failure
  assert_output --partial 'declares no intakes'
}

@test "intake: a plan announces the create and writes no lock" {
  declare_intake ""
  run intake "$STUBS"
  assert_success
  assert_output --partial 'docs@example.com: would be created on linear'
  assert_output --partial 'planned; --apply records it in the lockfile'
  [ ! -f "$OWNER/.ops/lock" ]
  run cat "$LOG"
  assert_line --index 0 'team ASK'
  refute_output --partial 'create {'
}

@test "intake: an apply creates the intake with its team, template and reply sync, and records the id and the generated address in the lock" {
  declare_intake ""
  run intake "$STUBS" --apply
  assert_success
  assert_output --partial 'docs@example.com: created on linear'
  assert_output --partial 'applied; the lock records the intakes'
  run cat "$LOG"
  assert_line --index 1 'create {"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true,"templateId":"tpl-1"}'
  run json_at "$(cat "$OWNER/.ops/lock")" .intake
  assert_struct '{"docs@example.com":{"id":"in-1","address":"abc@intake.linear.app","system":"linear"}}'
}

@test "intake: a second apply finds the intake by the id the lock records and leaves it as it is" {
  declare_intake ""
  intake "$STUBS" --apply > /dev/null 2>&1
  : > "$LOG"
  run intake "$STUBS" --apply
  assert_success
  assert_output --partial 'docs@example.com: unchanged on linear'
  run cat "$LOG"
  assert_line --index 1 'get in-1'
  refute_output --partial 'create'
  refute_output --partial 'update'
}

@test "intake: a found intake that drifted is updated, and only announced without --apply" {
  declare_intake "    replies: false"
  intake "$STUBS" --apply > /dev/null 2>&1
  : > "$LOG"
  run intake "$STUBS"
  assert_success
  assert_output --partial 'docs@example.com: would be updated on linear'
  run cat "$LOG"
  refute_output --partial 'update'

  : > "$LOG"
  run intake "$STUBS" --apply
  assert_success
  assert_output --partial 'docs@example.com: updated on linear'
  run cat "$LOG"
  assert_line --index 1 'get in-1'
  assert_line --index 2 'update in-1 {"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":false,"templateId":"tpl-1"}'
}

@test "intake: a declaration that names an id adopts that intake, and the lock records it" {
  declare_intake "    id: hand-made"
  run intake "$STUBS" --apply
  assert_success
  assert_output --partial 'docs@example.com: unchanged on linear'
  run cat "$LOG"
  assert_line --index 1 'get hand-made'
  run text_at "$(cat "$OWNER/.ops/lock")" '.intake."docs@example.com".id'
  assert_output 'hand-made'
}

@test "intake: fails naming the team and the template when the team has no template of that name" {
  cat > "$OWNER/.ops/config/intake.yaml" <<EOT
intakes:
  - address: docs@example.com
    team: ASK
    template: Bug report
EOT
  run intake "$STUBS"
  assert_failure
  assert_output --partial 'the team ASK has no template named Bug report'
}

@test "intake: an intake that names a tracker there is no plugin for fails naming the trackers there are" {
  declare_intake "    system: jira"
  run intake "$STUBS"
  assert_failure
  assert_output --partial 'jira'
  assert_output --partial 'linear'
}
