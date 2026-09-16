#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/kinds/api.sh"
  import "$SHELLOPS_DIR/interpreter/api.sh"
}

@test "kinds_prefix / kinds_fn: dashes become underscores" {
  run kinds_prefix fork-tree
  assert_output fork_tree

  run kinds_fn fork-tree run
  assert_output fork_tree_run
}

@test "kinds_name_of: the filename without its directory and the kind's suffix" {
  run kinds_name_of profile lib/forks/forks.profile.op.sh
  assert_output forks

  run kinds_name_of check lib/lint/comments/duplicate-file-doc.check.op.sh
  assert_output duplicate-file-doc
}

@test "kinds_answers: true for a role the plugin defines, false for one it leaves out, refused for a plugin not registered" {
  @widget.demo-answers() {
    @summary() { printf 'A demo.\n'; }
  }

  kinds_load widget demo-answers "summary run" "summary"

  run kinds_answers widget demo-answers summary
  assert_output true
  run kinds_answers widget demo-answers run
  assert_output false

  run kinds_answers widget demo-missing run
  assert_failure
  assert_output --partial "Unknown widget: demo-missing"
}

@test "kinds_load: loads a plugin's contract, registers it once, and is quiet on a repeat" {
  @widget.demo-load() {
    @summary() { printf 'A demo.\n'; }
    @run() { printf 'ran %s\n' "$#"; }
  }

  kinds_load widget demo-load "summary run" "summary run"
  kinds_load widget demo-load "summary run" "summary run"

  run kinds_registered widget demo-load
  assert_output true
  assert_equal "$(@len "$(kinds_names widget)")" 1
  run demo_load_run a b
  assert_output "ran 2"
}

@test "kinds_load: refuses a plugin missing a required role, naming it" {
  @widget.gappy() {
    @run() { :; }
  }
  run kinds_load widget gappy "summary run" "summary run"
  assert_failure
  assert_output --partial "widget gappy missing required role(s): summary"
  run kinds_registered widget gappy
  assert_output false
}

@test "kinds_load: a role the kind knows but does not require may be absent" {
  @widget.lean() {
    @run() { :; }
  }
  run kinds_load widget lean "summary run" "run"
  assert_success
}

@test "interpreter_load_kind: re-homes the inner @-roles away, leaving no @-named functions behind" {
  @widget.tidy() {
    @run() { :; }
    @summary() { :; }
  }
  interpreter_load_kind widget tidy @widget.tidy "summary run" "run"
  run bash -c 'declare -F | grep -c "@run\|@summary"'
  assert_output 0
}

@test "kinds_names / kinds_known: a kind nothing loaded is empty and unknown" {
  run kinds_names nothing
  assert_output '[]'
  run kinds_known nothing
  assert_output false
}

@test "kinds_call: runs a role by name with its arguments" {
  @widget.caller() {
    @run() { printf 'got %s and %s\n' "$1" "$2"; }
  }
  kinds_load widget caller "run" "run"

  run kinds_call widget caller run one two
  assert_success
  assert_output "got one and two"
}

@test "kinds_require_known: an unknown plugin names the kind's plugins; an unknown kind says so" {
  @widget.known() {
    @run() { :; }
  }
  kinds_load widget known "run" "run"

  run kinds_require_known widget stranger
  assert_failure
  assert_output --partial "Unknown widget: stranger"
  assert_output --partial "Expected one of: known"

  run kinds_require_known gadget anything
  assert_failure
  assert_output --partial "Unknown kind: gadget"
}

@test "kinds_assert_needs: quiet when the needs are present or none are declared, else names the install" {
  @widget.needy() {
    @run() { :; }
    @needs() { @arr sh no-such-program-here; }
  }
  @widget.needless() {
    @run() { :; }
  }
  @widget.fed() {
    @run() { :; }
    @needs() { @arr sh; }
  }
  kinds_load widget needy "run" "run"
  kinds_load widget needless "run" "run"
  kinds_load widget fed "run" "run"

  run kinds_assert_needs widget needy
  assert_failure
  assert_output "ERROR: needy needs no-such-program-here; install with ops install no-such-program-here"
  run kinds_assert_needs widget needless
  assert_success
  assert_output ""
  run kinds_assert_needs widget fed
  assert_success
}

@test "kinds_scan: a plugin whose import scans another kind is loaded, and so are the plugins after it" {
  __root="$BATS_TEST_TMPDIR/nested"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/kinds/nested/"* "$__root/"
  export KINDS_NESTED_ROOT="$__root"

  kinds_scan widget "$__root" "summary" "summary"
  assert_equal "$(kinds_registered widget outer-a)" true
  assert_equal "$(kinds_registered widget outer-b)" true
  assert_equal "$(kinds_registered widget outer-c)" true
  assert_equal "$(kinds_registered gadget inner)" true
}

@test "kinds_scan: finds every plugin of the kind under a root, a space in the path included" {
  __root="$BATS_TEST_TMPDIR/has space/lib"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$__root/"

  kinds_scan profile "$BATS_TEST_TMPDIR/has space" "summary needs run report" "summary run report"
  run kinds_registered profile demo
  assert_output true
}

@test "kinds_load and kinds_call: the registry adds no subprocess to loading the contract" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  preamble="$TEST_DIR/fixtures/kinds/quiet.preamble.sh"
  forks_trace "$BATS_TEST_TMPDIR/contract.txt" bash -c ". '$preamble'; interpreter_load_kind widget quiet @widget.quiet run run"
  forks_trace "$BATS_TEST_TMPDIR/registry.txt" bash -c ". '$preamble'; kinds_load widget quiet run run; kinds_call widget quiet run; kinds_require_known widget quiet"
  assert_equal "$(forks_totals "$BATS_TEST_TMPDIR/registry.txt")" "$(forks_totals "$BATS_TEST_TMPDIR/contract.txt")"
}

@test "kinds_load_flat: a plugin spelling its roles as plain functions loads, registers once, and re-homes nothing" {
  @gadget.flat() {
    flat_summary() { printf 'Flat.\n'; }
    flat_run() { printf 'ran %s\n' "$#"; }
  }

  kinds_load_flat gadget flat "summary run"
  kinds_load_flat gadget flat "summary run"

  run kinds_registered gadget flat
  assert_output true
  assert_equal "$(@len "$(kinds_names gadget)")" 1
  run kinds_call gadget flat run a b
  assert_output "ran 2"
  run kinds_answers gadget flat report
  assert_output false
}

@test "kinds_load_flat: refuses a plugin nothing defines, and one missing a required role, naming each" {
  run kinds_load_flat gadget absent "run"
  assert_failure
  assert_output --partial "no plugin @gadget.absent is defined"

  @gadget.short() {
    short_summary() { :; }
  }
  run kinds_load_flat gadget short "summary run"
  assert_failure
  assert_output --partial "gadget short does not define run"
  run kinds_registered gadget short
  assert_output false
}

@test "kinds_register: a module that defines the plain functions itself registers the name, once" {
  declared_run() { printf 'declared\n'; }

  kinds_register gadget declared "run"
  kinds_register gadget declared "run"

  assert_equal "$(kinds_names gadget)" '["declared"]'
  run kinds_call gadget declared run
  assert_output "declared"
}

@test "kinds_call: a role the plugin leaves out is refused naming it, not reached for as a command" {
  @gadget.terse() {
    terse_run() { :; }
  }
  kinds_load_flat gadget terse "run"

  run kinds_call gadget terse report
  assert_failure
  assert_output "ERROR: terse does not answer report"
}

@test "kinds_scan_flat: finds and loads every plain-function plugin of the kind under a root" {
  kinds_scan_flat gadget "$TEST_DIR/fixtures/kinds/flat" "summary run"

  assert_equal "$(kinds_names gadget)" '["plain"]'
  run kinds_call gadget plain summary
  assert_output "A plain gadget."
}

@test "kinds_load_flat and kinds_call: loading a plain-function plugin and calling it start no subprocess" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  preamble="$TEST_DIR/fixtures/kinds/flat.preamble.sh"
  forks_trace "$BATS_TEST_TMPDIR/import.txt" bash -c ". '$preamble'"
  forks_trace "$BATS_TEST_TMPDIR/flat.txt" bash -c ". '$preamble'; kinds_load_flat gadget still run; kinds_call gadget still run; kinds_register gadget still run"
  assert_equal "$(forks_totals "$BATS_TEST_TMPDIR/flat.txt")" "$(forks_totals "$BATS_TEST_TMPDIR/import.txt")"
}
