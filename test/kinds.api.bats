#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/kinds/api.sh"
  import "$SHELLOPS_DIR/interpreter/api.sh"
}

@test "kinds__prefix / kinds__fn: dashes become underscores" {
  run kinds__prefix fork-tree
  assert_output fork_tree

  run kinds__fn fork-tree run
  assert_output fork_tree_run
}

@test "kinds__name_of: the filename without its directory and the kind's suffix" {
  run kinds__name_of profile lib/forks/forks.profile.op.sh
  assert_output forks

  run kinds__name_of check lib/log/println.check.op.sh
  assert_output println
}

@test "kinds__answers: true for a method the plugin defines, false for one it leaves out, refused for a plugin not registered" {
  @widget.demo-answers() {
    @summary() { printf 'A demo.\n'; }
  }

  kinds__load widget demo-answers "summary run" "summary"

  run kinds__answers widget demo-answers summary
  assert_output true
  run kinds__answers widget demo-answers run
  assert_output false

  run kinds__answers widget demo-missing run
  assert_failure
  assert_output --partial "Unknown widget: demo-missing"
}

@test "kinds__load: loads a plugin's contract, registers it once, and is quiet on a repeat" {
  @widget.demo-load() {
    @summary() { printf 'A demo.\n'; }
    @run() { printf 'ran %s\n' "$#"; }
  }

  kinds__load widget demo-load "summary run" "summary run"
  kinds__load widget demo-load "summary run" "summary run"

  run kinds__registered widget demo-load
  assert_output true
  @len count "$(kinds__names widget)"
  assert_equal "$count" 1
  run demo_load_run a b
  assert_output "ran 2"
}

@test "kinds__load: refuses a plugin missing a required method, naming it" {
  @widget.gappy() {
    @run() { :; }
  }
  run kinds__load widget gappy "summary run" "summary run"
  assert_failure
  assert_output --partial "widget gappy missing required role(s): summary"
  run kinds__registered widget gappy
  assert_output false
}

@test "kinds__load: a method the kind knows but does not require may be absent" {
  @widget.lean() {
    @run() { :; }
  }
  run kinds__load widget lean "summary run" "run"
  assert_success
}

@test "interpreter__load_kind: re-homes the inner @-methods away, leaving no @-named functions behind" {
  @widget.tidy() {
    @run() { :; }
    @summary() { :; }
  }
  interpreter__load_kind widget tidy @widget.tidy "summary run" "run"
  run bash -c 'declare -F | grep -c "@run\|@summary"'
  assert_output 0
}

@test "kinds__names / kinds__known: a kind nothing loaded is empty and unknown" {
  run kinds__names nothing
  assert_struct '[]'
  run kinds__known nothing
  assert_output false
}

@test "kinds__call: a method that delegates to its qualified name keeps that function" {
  widget__held__run() { printf 'held %s\n' "$1"; }
  @widget.held() {
    @run() { widget__held__run "$1"; }
  }
  kinds__load widget held "run" "run"

  run kinds__call widget held run once
  assert_success
  assert_output "held once"
  run held_run once
  assert_success
  assert_output "held once"
}

@test "kinds__call: runs a method by name with its arguments" {
  @widget.caller() {
    @run() { printf 'got %s and %s\n' "$1" "$2"; }
  }
  kinds__load widget caller "run" "run"

  run kinds__call widget caller run one two
  assert_success
  assert_output "got one and two"
}

@test "kinds__call / kinds__answers: two plugins of one name in different kinds each answer for themselves" {
  @widget.twin-pair() {
    @summary() { printf 'the widget\n'; }
  }
  @gadget.twin-pair() {
    @summary() { printf 'the gadget\n'; }
    @run() { printf 'the gadget runs\n'; }
  }

  kinds__load widget twin-pair "summary run" "summary"
  kinds__load gadget twin-pair "summary run" "summary"

  run kinds__call widget twin-pair summary
  assert_output "the widget"
  run kinds__call gadget twin-pair summary
  assert_output "the gadget"

  run kinds__answers widget twin-pair run
  assert_output false
  run kinds__answers gadget twin-pair run
  assert_output true

  run kinds__fn twin-pair summary
  assert_output twin_pair_summary
}

@test "kinds__load: a method's qualified name joins the kind, the plugin and the method with double underscores" {
  @widget.two-words() {
    @summary() { printf 'the widget\n'; }
  }
  @gadget.two-words() {
    @summary() { printf 'the gadget\n'; }
    @run() { printf 'the gadget runs\n'; }
  }

  kinds__load widget two-words "summary run" "summary"
  kinds__load gadget two-words "summary run" "summary"

  run command -v widget__two_words__summary
  assert_success
  run command -v gadget__two_words__run
  assert_success

  # The method the widget leaves out stays missing under its own kind, though
  # the gadget's flat two_words_run is defined.
  run command -v widget__two_words__run
  assert_failure
  run command -v two_words_run
  assert_success
}

@test "kinds__assert_needs: a plugin holds to its own @needs, not a same-named plugin's in another kind" {
  @widget.needy() {
    @run() { :; }
    @needs() { @arr __needs__out sh; println "$__needs__out"; }
  }
  @gadget.needy() {
    @run() { :; }
    @needs() { @arr __needs__out no-such-program-9fa2; println "$__needs__out"; }
  }

  kinds__load widget needy "run" "run"
  kinds__load gadget needy "run" "run"

  run kinds__assert_needs widget needy
  assert_success

  run kinds__assert_needs gadget needy
  assert_failure
  assert_output --partial "needy needs no-such-program-9fa2"
}

@test "kinds__require_known: an unknown plugin names the kind's plugins; an unknown kind says so" {
  @widget.known() {
    @run() { :; }
  }
  kinds__load widget known "run" "run"

  run kinds__require_known widget stranger
  assert_failure
  assert_output --partial "Unknown widget: stranger"
  assert_output --partial "Expected one of: known"

  run kinds__require_known gadget anything
  assert_failure
  assert_output --partial "Unknown kind: gadget"
}

@test "kinds__assert_needs: quiet when the needs are present or none are declared, else names the install" {
  @widget.needy() {
    @run() { :; }
    @needs() { @arr __needs__out sh no-such-program-here; println "$__needs__out"; }
  }
  @widget.needless() {
    @run() { :; }
  }
  @widget.fed() {
    @run() { :; }
    @needs() { @arr __needs__out sh; println "$__needs__out"; }
  }
  kinds__load widget needy "run" "run"
  kinds__load widget needless "run" "run"
  kinds__load widget fed "run" "run"

  run kinds__assert_needs widget needy
  assert_failure
  assert_output "ERROR: needy needs no-such-program-here; install with ops install no-such-program-here"
  run kinds__assert_needs widget needless
  assert_success
  assert_output ""
  run kinds__assert_needs widget fed
  assert_success
}

@test "kinds__scan: a plugin whose import scans another kind is loaded, and so are the plugins after it" {
  __root="$BATS_TEST_TMPDIR/nested"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/kinds/nested/"* "$__root/"
  export KINDS_NESTED_ROOT="$__root"

  kinds__scan widget "$__root" "summary" "summary"
  assert_equal "$(kinds__registered widget outer-a)" true
  assert_equal "$(kinds__registered widget outer-b)" true
  assert_equal "$(kinds__registered widget outer-c)" true
  assert_equal "$(kinds__registered gadget inner)" true
}

@test "kinds__scan: finds every plugin of the kind under a root, a space in the path included" {
  __root="$BATS_TEST_TMPDIR/has space/lib"
  mkdir -p "$__root"
  cp "$TEST_DIR/fixtures/profile/demo.profile.op.sh" "$__root/"

  kinds__scan profile "$BATS_TEST_TMPDIR/has space" "summary needs run report" "summary run report"
  run kinds__registered profile demo
  assert_output true
}

@test "kinds__load and kinds__call: the registry adds no subprocess to loading the contract" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  preamble="$TEST_DIR/fixtures/kinds/quiet.preamble.sh"
  forks__trace "$BATS_TEST_TMPDIR/contract.txt" bash -c ". '$preamble'; interpreter__load_kind widget quiet @widget.quiet run run"
  forks__trace "$BATS_TEST_TMPDIR/registry.txt" bash -c ". '$preamble'; kinds__load widget quiet run run; kinds__call widget quiet run; kinds__require_known widget quiet"
  assert_equal "$(forks__totals "$BATS_TEST_TMPDIR/registry.txt")" "$(forks__totals "$BATS_TEST_TMPDIR/contract.txt")"
}

@test "kinds__load_flat: a plugin spelling its methods as plain functions loads, registers once, and re-homes nothing" {
  @gadget.flat() {
    flat_summary() { printf 'Flat.\n'; }
    flat_run() { printf 'ran %s\n' "$#"; }
  }

  kinds__load_flat gadget flat "summary run"
  kinds__load_flat gadget flat "summary run"

  run kinds__registered gadget flat
  assert_output true
  @len count "$(kinds__names gadget)"
  assert_equal "$count" 1
  run kinds__call gadget flat run a b
  assert_output "ran 2"
  run kinds__answers gadget flat report
  assert_output false
}

@test "kinds__load_flat: refuses a plugin nothing defines, and one missing a required method, naming each" {
  run kinds__load_flat gadget absent "run"
  assert_failure
  assert_output --partial "no plugin @gadget.absent is defined"

  @gadget.short() {
    short_summary() { :; }
  }
  run kinds__load_flat gadget short "summary run"
  assert_failure
  assert_output --partial "gadget short does not define run"
  run kinds__registered gadget short
  assert_output false
}

@test "kinds__register: a module that defines the plain functions itself registers the name, once" {
  declared_run() { printf 'declared\n'; }

  kinds__register gadget declared "run"
  kinds__register gadget declared "run"

  assert_equal "$(json_of "$(kinds__names gadget)")" '["declared"]'
  run kinds__call gadget declared run
  assert_output "declared"
}

@test "kinds__call: a method the plugin leaves out is refused naming it, not reached for as a command" {
  @gadget.terse() {
    terse_run() { :; }
  }
  kinds__load_flat gadget terse "run"

  run kinds__call gadget terse report
  assert_failure
  assert_output "ERROR: terse does not answer report"
}

@test "kinds__scan_flat: finds and loads every plain-function plugin of the kind under a root" {
  kinds__scan_flat gadget "$TEST_DIR/fixtures/kinds/flat" "summary run"

  assert_equal "$(json_of "$(kinds__names gadget)")" '["plain"]'
  run kinds__call gadget plain summary
  assert_output "A plain gadget."
}

@test "kinds__load_flat and kinds__call: loading a plain-function plugin and calling it start no subprocess" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  preamble="$TEST_DIR/fixtures/kinds/flat.preamble.sh"
  forks__trace "$BATS_TEST_TMPDIR/import.txt" bash -c ". '$preamble'"
  forks__trace "$BATS_TEST_TMPDIR/flat.txt" bash -c ". '$preamble'; kinds__load_flat gadget still run; kinds__call gadget still run; kinds__register gadget still run"
  assert_equal "$(forks__totals "$BATS_TEST_TMPDIR/flat.txt")" "$(forks__totals "$BATS_TEST_TMPDIR/import.txt")"
}
