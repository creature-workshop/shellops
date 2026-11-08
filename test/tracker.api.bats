#!/usr/bin/env bats
# Covers the tracker kind (lib/tracker/api.sh): the scopes a repository
# declares, the types and the default states, the file tracker (lib/tracker/_file.sh) through the
# facade and through ops plan (reading a plan and one ticket, updating a
# ticket, linking and unlinking an edge, creating and deleting a ticket, and
# what a wrong key or state says),
# and the union plan over two trackers (lib/tracker/merge.jq) with an edge
# written in prose between them, held to lib/tracker/plan.schema.json.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/tracker/api.sh"

  TMPROOT="$(mktemp -d)"
  export PROJ="$TMPROOT"
  mkdir -p "$TMPROOT/.ops/config" "$TMPROOT/.ops/data"
}

teardown() {
  rm -rf "$TMPROOT"
}


# A struct as one compact line, so a comparison reads the same however it was printed.
compact() {
  jq -c . <<< "$1"
}

# The repository's manifest declaration, from the YAML text $1.
declare_manifest() {
  printf '%s\n' "$1" > "$TMPROOT/.ops/config/manifest.yaml"
}

# A plan file of two milestones and three tickets, T-3 blocked by T-2.
write_plan() {
  cat > "$TMPROOT/.ops/data/plan.yaml" <<'YAML'
prefix: T
milestones:
  - id: ship
    name: Ship
    target: '2026-11-06'
  - id: win
    name: Win
tickets:
  - key: T-1
    title: Build it
    state: todo
    estimate: 2
    milestone: ship
  - key: T-2
    title: Review it
    state: in_progress
    milestone: ship
  - key: T-3
    title: Demo it
    state: todo
    milestone: win
    blocked_by: [T-2]
YAML
}

# A scope over the plan file, declared in the manifest.
file_scope() {
  declare_manifest 'name: Demo
tracker:
  kind: file
  key: .ops/data/plan.yaml'
  write_plan
  tracker__scope
}

@test "tracker__names: the linear and file trackers load from lib, in path order" {
  run tracker__names
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '["linear","file"]'
}

@test "tracker__is_type and tracker__default_states: the six types, and the states a tracker has when it declares none" {
  assert_equal "$(tracker__is_type in_review)" true
  assert_equal "$(tracker__is_type finished)" false
  assert_equal "$(json_of "$(compact "$(@pluck "$(tracker__default_states)" '.name')")")" '["backlog","todo","in_progress","in_review","done","cancelled"]'
}

@test "tracker__state_named: the state by its name, or the names there are" {
  run tracker__state_named "$(tracker__default_states)" in_review
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '{"name":"in_review","type":"in_review"}'

  run tracker__state_named "$(tracker__default_states)" finished
  assert_failure
  assert_output --partial "no state named finished; the tracker's states: backlog, todo"
}

@test "tracker__scopes: the manifest's trackers list, each named, with its org, key and project" {
  declare_manifest 'name: Demo
trackers:
  - kind: linear
    key: SHOP
    project: Hermes Hackathon
  - name: public
    kind: github
    org: creature-workshop
    key: hermes-agent'

  run tracker__scopes
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '[{"name":"linear","kind":"linear","org":"","key":"SHOP","project":"Hermes Hackathon"},{"name":"public","kind":"github","org":"creature-workshop","key":"hermes-agent","project":""}]'
}

@test "tracker__scope: a single tracker block is a list of one, and the first scope" {
  declare_manifest 'name: Demo
tracker:
  kind: linear
  key: SHOP
  project: Hermes Hackathon'

  run tracker__scope
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '{"name":"linear","kind":"linear","org":"","key":"SHOP","project":"Hermes Hackathon"}'
}

@test "tracker__scopes: a manifest naming a linear team and keeping a plan file gets a scope for each" {
  declare_manifest 'name: Demo
linear-team: OPS'
  write_plan

  run tracker__scopes
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '[{"name":"linear","kind":"linear","org":"","key":"OPS","project":""},{"name":"file","kind":"file","org":"","key":".ops/data/plan.yaml","project":""}]'
}

@test "tracker__scopes: a repository declaring no tracker fails saying what declares one" {
  declare_manifest 'name: Demo'

  run tracker__scopes
  assert_failure
  assert_output --partial "declares no tracker"
  assert_output --partial ".ops/data/plan.yaml"
}

@test "tracker__scope_named: the scope by its name, or the names there are" {
  scopes="$(@arr "$(tracker__new_scope file .ops/data/plan.yaml)" "$(tracker__new_scope file .ops/data/public.yaml "" public)")"

  run tracker__scope_named "$scopes" public
  assert_success
  assert_equal "$(@get "$output" '.key')" .ops/data/public.yaml

  run tracker__scope_named "$scopes" jira
  assert_failure
  assert_output --partial "no tracker named jira; the declared ones: file, public"
}

@test "tracker__plan file: the default states, the milestones in order, every ticket with its state, and the edges by key" {
  scope="$(file_scope)"

  run tracker__plan "$scope"
  assert_success
  assert_equal "$(@len "$(@get "$output" '.states')")" 6
  assert_equal "$(json_of "$(compact "$(@get "$output" '.tickets[1].state')")")" '{"name":"in_progress","type":"in_progress"}'
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$output" '.milestones')" '.name')")")" '["Ship","Win"]'
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$output" '.tickets')" '.key')")")" '["T-1","T-2","T-3"]'
  assert_equal "$(json_of "$(compact "$(@get "$output" '.edges')")")" '[{"blocker":"T-2","blocked":"T-3"}]'
  assert_equal "$(@get "$output" '.tickets[0].estimate')" 2
}

@test "tracker__update file: the state and the milestone change in the file and in the next read" {
  scope="$(file_scope)"
  changes="$(@set "$(tracker__new_changes)" '.state' "$(@wrap in_review)" '.milestone' "$(@wrap win)")"

  run tracker__update "$scope" T-1 "$changes"
  assert_success
  assert_equal "$(@get "$output" '.state.name')" in_review
  assert_equal "$(@get "$output" '.milestone')" win
  assert_equal "$(@get "$(tracker__plan "$scope")" '.tickets[0].state.type')" in_review
}

@test "tracker__link and tracker__unlink file: an edge appears once and goes away" {
  scope="$(file_scope)"

  run tracker__link "$scope" T-1 T-3
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '{"blocker":"T-1","blocked":"T-3"}'
  tracker__link "$scope" T-1 T-3 > /dev/null
  assert_equal "$(@len "$(@get "$(tracker__plan "$scope")" '.edges')")" 2

  tracker__unlink "$scope" T-1 T-3
  assert_equal "$(json_of "$(compact "$(@get "$(tracker__plan "$scope")" '.edges')")")" '[{"blocker":"T-2","blocked":"T-3"}]'
}

@test "tracker__create file: the next key of the prefix, under the milestone, in the first todo state when none is named, in the next read" {
  scope="$(file_scope)"
  ticket="$(@set "$(tracker__new_ticket)" '.title' "$(@wrap "Record the demo")" '.milestone' "$(@wrap win)" '.estimate' 2)"

  run tracker__create "$scope" "$ticket"
  assert_success
  assert_equal "$(@get "$output" '.key')" T-4
  assert_equal "$(@get "$output" '.state.name')" todo
  assert_equal "$(@get "$output" '.estimate')" 2
  assert_equal "$(@get "$output" '.tracker')" file
  assert_equal "$(@get "$(tracker__plan "$scope")" '.tickets[3].title')" "Record the demo"
}

@test "tracker__ticket and tracker__delete file: one ticket by key, and after the delete neither it nor the edge to it is in the next read" {
  scope="$(file_scope)"

  run tracker__ticket "$scope" T-2
  assert_success
  assert_equal "$(@get "$output" '.title')" "Review it"
  assert_equal "$(@get "$output" '.tracker')" file

  run tracker__tickets "$scope"
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.tracker')")")" '["file","file","file"]'

  run tracker__tickets "$scope" "$(@set "$(tracker__new_filter)" '.type' "$(@wrap todo)" '.milestone' "$(@wrap win)")"
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.key')")")" '["T-3"]'

  run tracker__tickets "$scope" "$(@set "$(tracker__new_filter)" '.state' "$(@wrap in_progress)")"
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.key')")")" '["T-2"]'

  run tracker__delete "$scope" T-2
  assert_success
  assert_equal "$output" ""
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$(tracker__plan "$scope")" '.tickets')" '.key')")")" '["T-1","T-3"]'
  assert_equal "$(json_of "$(compact "$(@get "$(tracker__plan "$scope")" '.edges')")")" '[]'

  run tracker__ticket "$scope" T-2
  assert_failure
  assert_output --partial "no ticket T-2"
}

@test "tracker__update file: an unknown key and a state the file does not have each fail naming it" {
  scope="$(file_scope)"

  run tracker__update "$scope" T-9 "$(tracker__new_changes)"
  assert_failure
  assert_output --partial "no ticket T-9"

  run tracker__update "$scope" T-1 "$(@set "$(tracker__new_changes)" '.state' "$(@wrap finished)")"
  assert_failure
  assert_output --partial "no state named finished; the tracker's states: backlog, todo"
}

@test "ops plan: read, update and scopes print the structs the facade prints" {
  file_scope > /dev/null

  run "$SHELLOPS_DIR/cli/plan" scopes
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '[{"name":"file","kind":"file","org":"","key":".ops/data/plan.yaml","project":""}]'

  run "$SHELLOPS_DIR/cli/plan" update --key T-2 --state "done"
  assert_success
  assert_equal "$(@get "$output" '.state.name')" "done"

  run "$SHELLOPS_DIR/cli/plan" read
  assert_success
  assert_equal "$(@get "$output" '.tickets[1].state.type')" "done"

  run "$SHELLOPS_DIR/cli/plan" ticket --key T-3
  assert_success
  assert_equal "$(@get "$output" '.title')" "Demo it"

  run "$SHELLOPS_DIR/cli/plan" delete --key T-3
  assert_success
  assert_equal "$(@len "$(@get "$("$SHELLOPS_DIR/cli/plan" read)" '.tickets')")" 2
}

@test "ops plan: a verb without its flag, and an unknown verb, each fail naming it" {
  file_scope > /dev/null

  run "$SHELLOPS_DIR/cli/plan" update
  assert_failure
  assert_output --partial "--key is required"

  run "$SHELLOPS_DIR/cli/plan" burn
  assert_failure
  assert_output --partial "Unknown verb: burn"
}

# Two file trackers, the second named public with two states of its own:
# T-2 says in prose that P-1 and T-1 block it, and P-1 says it blocks T-2
# and is blocked by Q-7, which no tracker holds.
two_trackers() {
  declare_manifest 'name: Demo
trackers:
  - kind: file
    key: .ops/data/plan.yaml
  - name: public
    kind: file
    key: .ops/data/public.yaml'
  write_plan
  cat > "$TMPROOT/.ops/data/plan.yaml" <<'YAML'
prefix: T
milestones:
  - id: ship
    name: Ship
tickets:
  - key: T-1
    title: Build it
    state: todo
    milestone: ship
  - key: T-2
    title: Demo it
    state: todo
    milestone: ship
    description: |
      Blocked by public:P-1, T-1
YAML
  cat > "$TMPROOT/.ops/data/public.yaml" <<'YAML'
prefix: P
states:
  - {name: Open, type: todo}
  - {name: Shipped, type: done}
tickets:
  - key: P-1
    title: Release notes
    state: Open
    description: Blocks T-2 and nothing else. Blocked by Q-7.
YAML
}

@test "tracker__declared_plan: the union of two trackers, each ticket named for its tracker, with the edges prose adds and a stub for a key no tracker holds" {
  two_trackers

  run tracker__declared_plan
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$output" '.tickets')" '.key')")")" '["P-1","T-1","T-2","Q-7"]'
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$output" '.tickets')" '.tracker')")")" '["public","file","file",null]'
  assert_equal "$(@get "$output" '.tickets[3].stub')" true
  assert_equal "$(json_of "$(compact "$(@get "$output" '.edges')")")" '[{"blocker":"Q-7","blocked":"P-1"},{"blocker":"P-1","blocked":"T-2"},{"blocker":"T-1","blocked":"T-2"}]'
  assert_equal "$(json_of "$(compact "$(@pluck "$(@get "$output" '.milestones')" '.tracker')")")" '["file"]'
  assert_equal "$(@len "$(@get "$output" '.states')")" 8
  assert_equal "$(json_of "$(compact "$(@get "$output" '.states[6]')")")" '{"name":"Open","type":"todo","tracker":"public"}'
  assert_equal "$(json_of "$(compact "$(@get "$output" '.tickets[0].state')")")" '{"name":"Open","type":"todo"}'
}

@test "tracker__declared_states and ops plan states: every declared tracker's states, each named for its tracker" {
  two_trackers

  run tracker__declared_states
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.tracker')")")" '["file","file","file","file","file","file","public","public"]'

  run "$SHELLOPS_DIR/cli/plan" states
  assert_success
  assert_equal "$(json_of "$(compact "$(@get "$output" '.[7]')")")" '{"name":"Shipped","type":"done","tracker":"public"}'
}

@test "tracker__declared_plan and tracker__plan: both plans meet lib/tracker/plan.schema.json" {
  two_trackers

  @validate "$(tracker__declared_plan)" "$SHELLOPS_DIR/lib/tracker/plan.schema.json"
  @validate "$(tracker__plan "$(tracker__scope)")" "$SHELLOPS_DIR/lib/tracker/plan.schema.json"
}

@test "tracker__scope_of_ticket: the declared scope whose tracker holds the key, and a stub holds none" {
  two_trackers

  run tracker__scope_of_ticket P-1
  assert_success
  assert_equal "$(@get "$output" '.name')" public

  run tracker__scope_of_ticket Q-7
  assert_failure
  assert_output --partial "no ticket Q-7"
}

@test "tracker__update_ticket, tracker__link_tickets and tracker__create_in: by key across the declared trackers, and a link across trackers names the line to write" {
  two_trackers

  run tracker__update_ticket P-1 "$(@set "$(tracker__new_changes)" '.state' "$(@wrap Shipped)")"
  assert_success
  assert_equal "$(@get "$output" '.tracker')" public
  assert_equal "$(@get "$output" '.state.type')" "done"

  run tracker__link_tickets P-1 T-2
  assert_failure
  assert_output --partial 'write "Blocked by P-1" in T-2'"'"'s description'

  run tracker__create_in "" "$(@set "$(tracker__new_ticket)" '.title' "$(@wrap Plan)")"
  assert_success
  assert_equal "$(@get "$output" '.tracker')" file

  run tracker__find_ticket P-1
  assert_success
  assert_equal "$(@get "$output" '.tracker')" public

  run tracker__delete_ticket P-1
  assert_success
  run tracker__find_ticket P-1
  assert_failure
  assert_output --partial "no ticket P-1"
}

@test "ops plan: create goes to the tracker --tracker names, and a link across trackers is refused with the prose to write" {
  two_trackers

  run "$SHELLOPS_DIR/cli/plan" create --title Announce --tracker public
  assert_success
  assert_equal "$(@get "$output" '.key')" P-2
  assert_equal "$(@get "$output" '.tracker')" public

  run "$SHELLOPS_DIR/cli/plan" link --blocker P-1 --blocked T-2
  assert_failure
  assert_output --partial 'write "Blocked by P-1" in T-2'"'"'s description'

  run "$SHELLOPS_DIR/cli/plan" tickets --tracker public
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.key')")")" '["P-1","P-2"]'
  assert_equal "$(@get "$output" '.[0].tracker')" public

  run "$SHELLOPS_DIR/cli/plan" tickets --tracker public --state Open
  assert_success
  assert_equal "$(json_of "$(compact "$(@pluck "$output" '.key')")")" '["P-1","P-2"]'

  run "$SHELLOPS_DIR/cli/plan" tickets --tracker public --type "done"
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '[]'
}
