#!/usr/bin/env bats
# Covers the linear tracker (lib/linear/_tracker.sh) over canned answers from
# Linear's API: the team's states; the plan with its states, milestones,
# edges and a stub for an issue outside the scope; the state an update
# names; the tickets a filter keeps; one ticket by key and its delete; the relation an unlink drops; and
# what an unknown team says.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  import "$SHELLOPS_DIR/lib/tracker/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
  export LINEAR_API_KEY="test-key"
  SCOPE="$(tracker__new_scope linear T Hackathon)"
}

teardown() {
  rm -rf "${__http_mock__ROOT:-}"
}


# A struct as one compact line, so a comparison reads the same however it was printed.
compact() {
  jq -c . <<< "$1"
}

# Linear's answer to plan-team: one team T with the six usual states.
team_answer() {
  http_mock_enqueue '{"data":{"teams":{"nodes":[{"id":"team-1","key":"T","states":{"nodes":[
    {"id":"st-backlog","name":"Backlog","type":"backlog","position":0},
    {"id":"st-todo","name":"Todo","type":"unstarted","position":1},
    {"id":"st-progress","name":"In Progress","type":"started","position":2},
    {"id":"st-review","name":"In Review","type":"started","position":3},
    {"id":"st-done","name":"Done","type":"completed","position":4},
    {"id":"st-cancelled","name":"Canceled","type":"canceled","position":5}]}}]}}}'
}

# Linear's answer to plan-project: the project with two milestones.
project_answer() {
  http_mock_enqueue '{"data":{"projects":{"nodes":[{"id":"proj-1","name":"Hackathon","projectMilestones":{"nodes":[
    {"id":"ms-win","name":"Win","targetDate":"2026-11-07","sortOrder":1},
    {"id":"ms-ship","name":"Ship","targetDate":"2026-11-06","sortOrder":0}]}}]}}}'
}

# Linear's answer to plan-issues: T-1 blocked by OPS-9 outside the project, T-3 blocked by T-2; the project is
# under one initiative for T-1 and T-2 and under none for T-3.
issues_answer() {
  http_mock_enqueue '{"data":{"issues":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[
    {"id":"i-1","identifier":"T-1","title":"Build it","url":"u1","description":null,"estimate":2,"priority":null,"state":{"name":"Todo","type":"unstarted"},"assignee":null,"projectMilestone":{"id":"ms-ship"},"project":{"name":"Hackathon","initiatives":{"nodes":[{"name":"Creature Workshop"}]}},"relations":{"nodes":[]},"inverseRelations":{"nodes":[{"id":"rel-9","type":"blocks","issue":{"id":"i-9","identifier":"OPS-9","title":"Fix the runner","url":"u9","state":{"name":"In Progress","type":"started"}}}]}},
    {"id":"i-2","identifier":"T-2","title":"Review it","url":"u2","description":"","estimate":1,"priority":2,"state":{"name":"In Review","type":"started"},"assignee":{"name":"Jeff"},"projectMilestone":{"id":"ms-ship"},"project":{"name":"Hackathon","initiatives":{"nodes":[{"name":"Creature Workshop"}]}},"relations":{"nodes":[{"id":"rel-23","type":"blocks","relatedIssue":{"id":"i-3","identifier":"T-3","title":"Demo it","url":"u3","state":{"name":"Todo","type":"unstarted"}}}]},"inverseRelations":{"nodes":[]}},
    {"id":"i-3","identifier":"T-3","title":"Demo it","url":"u3","description":"","estimate":null,"priority":null,"state":{"name":"Todo","type":"unstarted"},"assignee":null,"projectMilestone":{"id":"ms-win"},"project":{"name":"Hackathon","initiatives":{"nodes":[]}},"relations":{"nodes":[]},"inverseRelations":{"nodes":[{"id":"rel-23","type":"blocks","issue":{"id":"i-2","identifier":"T-2","title":"Review it","url":"u2","state":{"name":"In Review","type":"started"}}}]}}]}}}'
}

@test "tracker__states linear: the team's states by position, each with its type" {
  team_answer

  run tracker__states "$SCOPE"
  assert_success
  assert_equal "$(json_of "$(compact "$output")")" '[{"name":"Backlog","type":"backlog"},{"name":"Todo","type":"todo"},{"name":"In Progress","type":"in_progress"},{"name":"In Review","type":"in_review"},{"name":"Done","type":"done"},{"name":"Canceled","type":"cancelled"}]'
}

@test "tracker__plan linear: the team's states, milestones by sort order, each ticket's state typed and laned, edges once, and a stub for the issue outside the scope" {
  team_answer
  project_answer
  issues_answer

  run tracker__plan "$SCOPE"
  assert_success
  @get at1 "$output" '.states'
  @pluck at2 "$at1" '.type'
  assert_equal "$(json_of "$(compact "$at2")")" '["backlog","todo","in_progress","in_review","done","cancelled"]'
  @get at3 "$output" '.milestones'
  @pluck at4 "$at3" '.name'
  assert_equal "$(json_of "$(compact "$at4")")" '["Ship","Win"]'
  @get at5 "$output" '.tickets'
  @pluck at6 "$at5" '.state.type'
  assert_equal "$(json_of "$(compact "$at6")")" '["todo","in_review","todo","in_progress"]'
  @get at7 "$output" '.tickets[1].state.name'
  assert_equal "$at7" "In Review"
  @get at8 "$output" '.tickets[3].stub'
  assert_equal "$at8" true
  @get at9 "$output" '.tickets[3].key'
  assert_equal "$at9" OPS-9
  @get at10 "$output" '.edges'
  assert_equal "$(json_of "$(compact "$at10")")" '[{"blocker":"OPS-9","blocked":"T-1"},{"blocker":"T-2","blocked":"T-3"}]'
  @get at11 "$output" '.tickets[1].assignee'
  assert_equal "$at11" Jeff
  @get at12 "$output" '.tickets'
  @pluck at13 "$at12" '.lane'
  assert_equal "$(compact "$at13")" '["Creature Workshop","Creature Workshop","Hackathon",null]'
}

@test "tracker__update linear: looks the issue up by key, sends the id of the team's state of that name and the milestone, and names the states on a name the team lacks" {
  http_mock_enqueue '{"data":{"issue":{"id":"i-1","identifier":"T-1"}}}'
  team_answer
  http_mock_enqueue '{"data":{"issueUpdate":{"success":true,"issue":{"id":"i-1","identifier":"T-1","title":"Build it","url":"u1","description":"","estimate":2,"priority":null,"state":{"name":"In Review","type":"started"},"assignee":null,"projectMilestone":{"id":"ms-win"}}}}}'
  @wrap at14 "In Review"
  @wrap at15 ms-win
  @set changes "$(tracker__new_changes)" '.state' "$at14" '.milestone' "$at15"

  run tracker__update "$SCOPE" T-1 "$changes"
  assert_success
  @get at16 "$output" '.state.type'
  assert_equal "$at16" in_review
  @get at17 "$output" '.milestone'
  assert_equal "$at17" ms-win
  assert_equal "$(json_at "$(sed -n 3p "$__http_mock__BODY_LOG")" .variables.input)" '{"stateId":"st-review","projectMilestoneId":"ms-win"}'

  http_mock_enqueue '{"data":{"issue":{"id":"i-1","identifier":"T-1"}}}'
  team_answer

  @wrap at18 Finished
  @set at19 "$(tracker__new_changes)" '.state' "$at18"
  run tracker__update "$SCOPE" T-1 "$at19"
  assert_failure
  assert_output --partial "no state named Finished; the team's states: Backlog, Todo"
}

@test "tracker__create linear: sends no state when the ticket names none, so the team's default applies, and the state's id when it does" {
  team_answer
  project_answer
  http_mock_enqueue '{"data":{"issueCreate":{"success":true,"issue":{"id":"i-4","identifier":"T-4","title":"Record the demo","url":"u4","description":"","estimate":null,"priority":null,"state":{"name":"Backlog","type":"backlog"},"assignee":null,"projectMilestone":null}}}}'
  @wrap at20 "Record the demo"
  @set ticket "$(tracker__new_ticket)" '.title' "$at20"

  run tracker__create "$SCOPE" "$ticket"
  assert_success
  @get at21 "$output" '.key'
  assert_equal "$at21" T-4
  @get at22 "$output" '.state.type'
  assert_equal "$at22" backlog
  assert_equal "$(sed -n 3p "$__http_mock__BODY_LOG" | jq -c '.variables.input | keys')" '["description","projectId","teamId","title"]'

  team_answer
  project_answer
  http_mock_enqueue '{"data":{"issueCreate":{"success":true,"issue":{"id":"i-5","identifier":"T-5","title":"Post it","url":"u5","description":"","estimate":null,"priority":null,"state":{"name":"In Progress","type":"started"},"assignee":null,"projectMilestone":null}}}}'

  @wrap at23 "In Progress"
  @set at24 "$ticket" '.state' "$at23"
  run tracker__create "$SCOPE" "$at24"
  assert_success
  assert_equal "$(text_at "$(sed -n 6p "$__http_mock__BODY_LOG")" .variables.input.stateId)" st-progress
}

@test "tracker__tickets linear: the state, milestone and assignee go to Linear as the issue filter, and the type is applied after" {
  http_mock_enqueue '{"data":{"issues":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[
    {"id":"i-2","identifier":"T-2","title":"Review it","url":"u2","description":"","estimate":1,"priority":2,"state":{"name":"In Review","type":"started"},"assignee":{"name":"Jeff"},"projectMilestone":{"id":"ms-ship"}},
    {"id":"i-4","identifier":"T-4","title":"Fix it","url":"u4","description":"","estimate":null,"priority":null,"state":{"name":"In Progress","type":"started"},"assignee":{"name":"Jeff"},"projectMilestone":{"id":"ms-ship"}}]}}}'
  @wrap at25 Jeff
  @wrap at26 ms-ship
  @wrap at27 in_review
  @set filter "$(tracker__new_filter)" '.assignee' "$at25" '.milestone' "$at26" '.type' "$at27"

  run tracker__tickets "$SCOPE" "$filter"
  assert_success
  @pluck at26 "$output" '.key'
  assert_equal "$(json_of "$(compact "$at26")")" '["T-2"]'
  @get at27 "$output" '.[0].tracker'
  assert_equal "$at27" linear
  assert_equal "$(json_at "$(sed -n 1p "$__http_mock__BODY_LOG")" .variables.filter)" '{"team":{"key":{"eq":"T"}},"project":{"name":{"eq":"Hackathon"}},"projectMilestone":{"id":{"eq":"ms-ship"}},"assignee":{"name":{"eq":"Jeff"}}}'
}

@test "tracker__ticket and tracker__delete linear: one issue by its identifier, and the delete of the id it resolves to" {
  http_mock_enqueue '{"data":{"issue":{"id":"i-2","identifier":"T-2","title":"Review it","url":"u2","description":"","estimate":1,"priority":2,"state":{"name":"In Review","type":"started"},"assignee":{"name":"Jeff"},"projectMilestone":{"id":"ms-ship"}}}}'

  run tracker__ticket "$SCOPE" T-2
  assert_success
  @get at30 "$output" '.state.type'
  assert_equal "$at30" in_review
  @get at31 "$output" '.tracker'
  assert_equal "$at31" linear

  http_mock_enqueue '{"data":{"issue":null}}'

  run tracker__ticket "$SCOPE" T-9
  assert_failure
  assert_output --partial "no ticket T-9"

  http_mock_enqueue '{"data":{"issue":{"id":"i-2","identifier":"T-2"}}}'
  http_mock_enqueue '{"data":{"issueDelete":{"success":true}}}'

  run tracker__delete "$SCOPE" T-2
  assert_success
  assert_equal "$(json_at "$(sed -n 4p "$__http_mock__BODY_LOG")" .variables)" '{"id":"i-2"}'
}

@test "tracker__unlink linear: finds the relation the blocker holds and deletes it" {
  http_mock_enqueue '{"data":{"issue":{"id":"i-3","identifier":"T-3","relations":{"nodes":[]},"inverseRelations":{"nodes":[{"id":"rel-23","type":"blocks","issue":{"identifier":"T-2"}}]}}}}'
  http_mock_enqueue '{"data":{"issueRelationDelete":{"success":true}}}'

  run tracker__unlink "$SCOPE" T-2 T-3
  assert_success
  assert_equal "$(json_at "$(sed -n 2p "$__http_mock__BODY_LOG")" .variables)" '{"id":"rel-23"}'
}

@test "tracker__plan linear: a team Linear does not know fails naming its key" {
  http_mock_enqueue '{"data":{"teams":{"nodes":[]}}}'

  run tracker__plan "$(tracker__new_scope linear NOPE)"
  assert_failure
  assert_output --partial "no Linear team with the key NOPE"
}
