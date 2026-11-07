#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/linear/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The linear tracker's work, a plugin of the tracker kind (lib/tracker/api.sh
says what the roles mean) kept with the Linear library it is built on: a
scope's key is a Linear team's key, one of its projects the scope's
project, and the plan is read and written through Linear's API with the
plan-*.graphql documents beside this file. The key comes from
LINEAR_API_KEY, the variable lib/linear declares.

The team's workflow states are the tracker's states, by position, each
named as the team names it, with Linear's type as its type: backlog,
unstarted, started, completed and canceled as backlog, todo, in_progress,
done and cancelled, and a started state whose name says review as
in_review. An update names a state as the team names it. Edges are
Linear's blocks relations, and a related issue outside the scope is a stub.
The jq programs beside this file do the reading of Linear's answers.
FRAGMENT

# CONST: The directory of this module's jq programs, the tracker_*.jq files beside it.
__linear__tracker__DIR="$SHELLOPS_DIR/lib/linear"

: <<'FUN'
Prints the Linear options every call takes: the key from LINEAR_API_KEY.
FUN
__linear__tracker__options() {
  @set "$(linear__new_linear_options)" '.token' "$(@wrap "${LINEAR_API_KEY:-}")"
}

: <<'FUN'
Prints the team record of <scope>, with its states, failing when Linear has
no team with that key.
FUN
__linear__tracker__team() {
  __linear__tracker__team__answer="$(linear__request plan-team "$(@obj '.key' "$(@wrap "$(@get "$1" '.key')")")" "$(__linear__tracker__options)")" || return 1
  __linear__tracker__team__teams="$(@get "$__linear__tracker__team__answer" '.teams.nodes')"
  if @empty "$__linear__tracker__team__teams"; then
    error "no Linear team with the key $(@get "$1" '.key')"
    return 1
  fi

  @first "$__linear__tracker__team__teams"
}

: <<'FUN'
Prints the project record of <scope>, with its milestones, and nothing when
the scope names no project. Fails when Linear has no project with that name.
FUN
__linear__tracker__project() {
  __linear__tracker__project__name="$(@get "$1" '.project' '')"
  if ! @defined "$__linear__tracker__project__name"; then
    return 0
  fi

  __linear__tracker__project__answer="$(linear__request plan-project "$(@obj '.name' "$(@wrap "$__linear__tracker__project__name")")" "$(__linear__tracker__options)")" || return 1
  __linear__tracker__project__projects="$(@get "$__linear__tracker__project__answer" '.projects.nodes')"
  if @empty "$__linear__tracker__project__projects"; then
    error "no Linear project named $__linear__tracker__project__name"
    return 1
  fi

  @first "$__linear__tracker__project__projects"
}

: <<'FUN'
Prints the issue filter of <scope>: the team by key, and the project by name
when the scope names one.
FUN
__linear__tracker__filter() {
  __linear__tracker__filter__filter="$(@obj '.team' "$(@obj '.key' "$(@obj '.eq' "$(@wrap "$(@get "$1" '.key')")")")")"
  __linear__tracker__filter__project="$(@get "$1" '.project' '')"
  if @defined "$__linear__tracker__filter__project"; then
    __linear__tracker__filter__filter="$(@set "$__linear__tracker__filter__filter" '.project' "$(@obj '.name' "$(@obj '.eq' "$(@wrap "$__linear__tracker__filter__project")")")")"
  fi

  println "$__linear__tracker__filter__filter"
}

: <<'FUN'
Prints the issue filter of <scope> narrowed by the parts of the filter
<filter> Linear takes: the state by name, the milestone by id and the
assignee by name. The state's type is not Linear's to filter by, since
in_review is a started state told apart by its name, so the tracker applies
it after the read.
FUN
__linear__tracker__tickets_filter() {
  __linear__tracker__tickets_filter__filter="$(__linear__tracker__filter "$1")"
  __linear__tracker__tickets_filter__state="$(@get "$2" '.state' '')"
  __linear__tracker__tickets_filter__milestone="$(@get "$2" '.milestone' '')"
  __linear__tracker__tickets_filter__assignee="$(@get "$2" '.assignee' '')"
  if @defined "$__linear__tracker__tickets_filter__state"; then
    __linear__tracker__tickets_filter__filter="$(@set "$__linear__tracker__tickets_filter__filter" '.state' "$(@obj '.name' "$(@obj '.eq' "$(@wrap "$__linear__tracker__tickets_filter__state")")")")"
  fi

  if @defined "$__linear__tracker__tickets_filter__milestone"; then
    __linear__tracker__tickets_filter__filter="$(@set "$__linear__tracker__tickets_filter__filter" '.projectMilestone' "$(@obj '.id' "$(@obj '.eq' "$(@wrap "$__linear__tracker__tickets_filter__milestone")")")")"
  fi

  if @defined "$__linear__tracker__tickets_filter__assignee"; then
    __linear__tracker__tickets_filter__filter="$(@set "$__linear__tracker__tickets_filter__filter" '.assignee' "$(@obj '.name' "$(@obj '.eq' "$(@wrap "$__linear__tracker__tickets_filter__assignee")")")")"
  fi

  println "$__linear__tracker__tickets_filter__filter"
}

: <<'PUB_FUN'
Implements @tickets: prints the tickets of <scope> that <filter> keeps,
read from Linear with the filter's state, milestone and assignee in the
query and its type applied after.
PUB_FUN
linear__tracker__tickets() {
  __linear__tracker__tickets__filter="$(__linear__tracker__tickets_filter "$1" "$2")"
  __linear__tracker__tickets__issues="$(linear__paginate plan-tickets "$(@obj '.filter' "$__linear__tracker__tickets__filter")" '.issues' "$(__linear__tracker__options)")" || return 1
  __linear__tracker__tickets__tickets="$(@jq "$__linear__tracker__DIR/tracker_tickets.jq" "$__linear__tracker__tickets__issues" -L "$__linear__tracker__DIR")"
  tracker__filter_tickets "$__linear__tracker__tickets__tickets" "$2"
}

: <<'FUN'
Prints every issue of <scope> as a struct array, across Linear's pages.
FUN
__linear__tracker__issues() {
  linear__paginate plan-issues "$(@obj '.filter' "$(__linear__tracker__filter "$1")")" '.issues' "$(__linear__tracker__options)"
}

: <<'FUN'
Prints Linear's id for the ticket <key>, failing, naming the key, when
Linear has no such issue.
FUN
__linear__tracker__issue_id() {
  __linear__tracker__issue_id__issue="$(linear__get_issue "$1" "$(__linear__tracker__options)" 2>/dev/null)" || true
  __linear__tracker__issue_id__id="$(@get "$__linear__tracker__issue_id__issue" '.id' '')"
  if ! @defined "$__linear__tracker__issue_id__id"; then
    error "no ticket $1 in the plan"
    return 1
  fi

  println "$__linear__tracker__issue_id__id"
}

: <<'FUN'
Prints the states of the team record <team>, by position, each with its
type.
FUN
__linear__tracker__states_of_team() {
  @jq "$__linear__tracker__DIR/tracker_states.jq" "$1" -L "$__linear__tracker__DIR"
}

: <<'FUN'
Prints the id of the state of the team record <team> named <name>, failing,
naming the team's states, when it has none of that name.
FUN
__linear__tracker__state_id() {
  __linear__tracker__state_id__id="$(@unwrap "$(@jq "$__linear__tracker__DIR/tracker_state_id.jq" "$1" --arg name "$2")")"
  if ! @defined "$__linear__tracker__state_id__id"; then
    error "no state named $2; the team's states: $(@join "$(@pluck "$(__linear__tracker__states_of_team "$1")" '.name')" ', ')"
    return 1
  fi

  println "$__linear__tracker__state_id__id"
}

: <<'FUN'
Prints the issue record <issue>, as Linear answered a mutation with it, as a
ticket of the plan.
FUN
__linear__tracker__ticket() {
  @jq "$__linear__tracker__DIR/tracker_ticket.jq" "$1" -L "$__linear__tracker__DIR"
}

: <<'PUB_FUN'
Implements @plan: prints the plan of <scope>, read from Linear.
PUB_FUN
linear__tracker__plan() {
  __linear__tracker__plan__team="$(__linear__tracker__team "$1")" || return 1
  __linear__tracker__plan__project="$(__linear__tracker__project "$1")" || return 1
  __linear__tracker__plan__issues="$(__linear__tracker__issues "$1")" || return 1
  if ! @defined "$__linear__tracker__plan__project"; then
    __linear__tracker__plan__project="$(@null)"
  fi

  __linear__tracker__plan__read="$(@obj \
    '.scope' "$1" \
    '.team' "$__linear__tracker__plan__team" \
    '.project' "$__linear__tracker__plan__project" \
    '.issues' "$__linear__tracker__plan__issues"
  )"
  @jq "$__linear__tracker__DIR/tracker_plan.jq" "$__linear__tracker__plan__read" -L "$__linear__tracker__DIR"
}

: <<'PUB_FUN'
Implements @states: prints the states of the team of <scope>.
PUB_FUN
linear__tracker__states() {
  __linear__tracker__states__team="$(__linear__tracker__team "$1")" || return 1
  __linear__tracker__states_of_team "$__linear__tracker__states__team"
}

: <<'PUB_FUN'
Implements @ticket: prints the ticket <key>, read from Linear, failing,
naming the key, when Linear has no such issue.
PUB_FUN
linear__tracker__ticket() {
  __linear__tracker__ticket__answer="$(linear__request plan-issue "$(@obj '.id' "$(@wrap "$2")")" "$(__linear__tracker__options)" 2>/dev/null)" || true
  __linear__tracker__ticket__issue="$(@get "$__linear__tracker__ticket__answer" '.issue' '')"
  if ! @defined "$(@get "$__linear__tracker__ticket__issue" '.id' '')"; then
    error "no ticket $2 in the plan"
    return 1
  fi

  __linear__tracker__ticket "$__linear__tracker__ticket__issue"
}

: <<'PUB_FUN'
Implements @delete: deletes the issue <key> in Linear, which drops its
relations with it.
PUB_FUN
linear__tracker__delete() {
  __linear__tracker__delete__id="$(__linear__tracker__issue_id "$2")" || return 1
  linear__request plan-delete "$(@obj '.id' "$(@wrap "$__linear__tracker__delete__id")")" "$(__linear__tracker__options)" > /dev/null
}

: <<'PUB_FUN'
Implements @update: changes the ticket <key> of <scope> by <changes> through an
issue update, and prints the ticket as Linear answers with it.
PUB_FUN
linear__tracker__update() {
  __linear__tracker__update__id="$(__linear__tracker__issue_id "$2")" || return 1
  __linear__tracker__update__input="$(@obj)"
  __linear__tracker__update__state="$(@get "$3" '.state' '')"
  __linear__tracker__update__milestone="$(@get "$3" '.milestone' '')"
  if @defined "$__linear__tracker__update__state"; then
    __linear__tracker__update__team="$(__linear__tracker__team "$1")" || return 1
    __linear__tracker__update__state_id="$(__linear__tracker__state_id "$__linear__tracker__update__team" "$__linear__tracker__update__state")" || return 1
    __linear__tracker__update__input="$(@set "$__linear__tracker__update__input" '.stateId' "$(@wrap "$__linear__tracker__update__state_id")")"
  fi

  if @defined "$__linear__tracker__update__milestone"; then
    __linear__tracker__update__input="$(@set "$__linear__tracker__update__input" '.projectMilestoneId' "$(@wrap "$__linear__tracker__update__milestone")")"
  fi

  __linear__tracker__update__answer="$(linear__request plan-update "$(@obj '.id' "$(@wrap "$__linear__tracker__update__id")" '.input' "$__linear__tracker__update__input")" "$(__linear__tracker__options)")" || return 1
  __linear__tracker__ticket "$(@get "$__linear__tracker__update__answer" '.issueUpdate.issue')"
}

: <<'PUB_FUN'
Implements @link: records in Linear that <blocker> blocks <blocked>, and
prints the edge.
PUB_FUN
linear__tracker__link() {
  __linear__tracker__link__blocker="$(__linear__tracker__issue_id "$2")" || return 1
  __linear__tracker__link__blocked="$(__linear__tracker__issue_id "$3")" || return 1
  __linear__tracker__link__input="$(@obj \
    '.issueId' "$(@wrap "$__linear__tracker__link__blocker")" \
    '.relatedIssueId' "$(@wrap "$__linear__tracker__link__blocked")" \
    '.type' "$(@wrap blocks)"
  )"
  linear__request plan-link "$(@obj '.input' "$__linear__tracker__link__input")" "$(__linear__tracker__options)" > /dev/null || return 1
  @obj '.blocker' "$(@wrap "$2")" '.blocked' "$(@wrap "$3")"
}

: <<'PUB_FUN'
Implements @unlink: drops the blocks relation <blocker> holds over
<blocked> in Linear, when there is one.
PUB_FUN
linear__tracker__unlink() {
  __linear__tracker__unlink__answer="$(linear__request plan-relations "$(@obj '.id' "$(@wrap "$3")")" "$(__linear__tracker__options)")" || return 1
  __linear__tracker__unlink__relation="$(@unwrap "$(@jq "$__linear__tracker__DIR/tracker_relation_id.jq" "$(@get "$__linear__tracker__unlink__answer" '.issue')" --arg blocker "$2")")"
  if ! @defined "$__linear__tracker__unlink__relation"; then
    return 0
  fi

  linear__request plan-unlink "$(@obj '.id' "$(@wrap "$__linear__tracker__unlink__relation")")" "$(__linear__tracker__options)" > /dev/null
}

: <<'PUB_FUN'
Implements @create: creates <ticket> in the team of <scope>, under its
project when it names one, in the team's default state when the ticket
names none, and prints the ticket with its key.
PUB_FUN
linear__tracker__create() {
  __linear__tracker__create__team="$(__linear__tracker__team "$1")" || return 1
  __linear__tracker__create__project="$(__linear__tracker__project "$1")" || return 1
  __linear__tracker__create__input="$(@obj \
    '.teamId' "$(@wrap "$(@get "$__linear__tracker__create__team" '.id')")" \
    '.title' "$(@wrap "$(@get "$2" '.title' '')")" \
    '.description' "$(@wrap "$(@get "$2" '.description' '')")"
  )"
  __linear__tracker__create__input="$(__linear__tracker__create_state "$__linear__tracker__create__input" "$2" "$__linear__tracker__create__team")" || return 1
  __linear__tracker__create__input="$(__linear__tracker__create_extras "$__linear__tracker__create__input" "$2" "$__linear__tracker__create__project")"
  __linear__tracker__create__answer="$(linear__request plan-create "$(@obj '.input' "$__linear__tracker__create__input")" "$(__linear__tracker__options)")" || return 1
  __linear__tracker__ticket "$(@get "$__linear__tracker__create__answer" '.issueCreate.issue')"
}

: <<'FUN'
Prints the create <input> with the state id of the team record <team> that
stands for the state <ticket> names, and unchanged when it names none, so
that Linear puts the issue in the team's default state.
FUN
__linear__tracker__create_state() {
  __linear__tracker__create_state__state="$(@get "$2" '.state' '')"
  if ! @defined "$__linear__tracker__create_state__state"; then
    println "$1"
    return 0
  fi

  __linear__tracker__create_state__id="$(__linear__tracker__state_id "$3" "$__linear__tracker__create_state__state")" || return 1
  @set "$1" '.stateId' "$(@wrap "$__linear__tracker__create_state__id")"
}

: <<'FUN'
Prints the create <input> with the project id, the milestone id and the
estimate added, each when the ticket <ticket> or the project record
<project> gives one.
FUN
__linear__tracker__create_extras() {
  __linear__tracker__create_extras__input="$1"
  __linear__tracker__create_extras__milestone="$(@get "$2" '.milestone' '')"
  __linear__tracker__create_extras__estimate="$(@get "$2" '.estimate' '')"
  if @defined "$3"; then
    __linear__tracker__create_extras__input="$(@set "$__linear__tracker__create_extras__input" '.projectId' "$(@wrap "$(@get "$3" '.id')")")"
  fi

  if @defined "$__linear__tracker__create_extras__milestone"; then
    __linear__tracker__create_extras__input="$(@set "$__linear__tracker__create_extras__input" '.projectMilestoneId' "$(@wrap "$__linear__tracker__create_extras__milestone")")"
  fi

  if @defined "$__linear__tracker__create_extras__estimate"; then
    __linear__tracker__create_extras__input="$(@set "$__linear__tracker__create_extras__input" '.estimate' "$__linear__tracker__create_extras__estimate")"
  fi

  println "$__linear__tracker__create_extras__input"
}
