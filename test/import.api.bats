#!/usr/bin/env bats
# Covers import: the files load in order, a missing one fails the call, and
# under functrace the load runs with bats' DEBUG trap off with both exactly as
# they were once it returns.

setup() {
  load helpers/json_setup.bash
  FIXTURES="$SHELLOPS_DIR/test/fixtures/import"
  IMPORT_LOADED=""
}

@test "import: sources the files in the order given" {
  import "$FIXTURES/second.sh" "$FIXTURES/first.sh"
  [ "$IMPORT_LOADED" = "second,first," ]
}

@test "import: fails naming the first file that does not exist" {
  run import "$FIXTURES/first.sh" "$FIXTURES/absent.sh" "$FIXTURES/second.sh"
  assert_failure
  assert_output "import: not found: $FIXTURES/absent.sh"
}

@test "import: passes a failing load's exit status through" {
  run import "$FIXTURES/fails.sh"
  [ "$status" -eq 3 ]
}

@test "import: a library loads with functrace off and no DEBUG trap set" {
  import "$FIXTURES/records.sh"
  case "$IMPORT_SEEN_FLAGS" in
    *T*) fail "functrace was still on during the load" ;;
  esac
  [ -z "$IMPORT_SEEN_TRAP" ]
}

@test "import: puts functrace and the DEBUG trap back" {
  before="$(trap -p DEBUG)"
  [ -n "$before" ]
  import "$FIXTURES/first.sh"
  case "$-" in
    *T*) ;;
    *) fail "functrace was not restored" ;;
  esac
  [ "$(trap -p DEBUG)" = "$before" ]
}

@test "import: puts both back when the load fails" {
  before="$(trap -p DEBUG)"
  import "$FIXTURES/fails.sh" || true
  case "$-" in
    *T*) ;;
    *) fail "functrace was not restored" ;;
  esac
  [ "$(trap -p DEBUG)" = "$before" ]
}

@test "import: leaves functrace off and the trap in place when functrace was off" {
  before="$(trap -p DEBUG)"
  set +T
  import "$FIXTURES/first.sh"
  flags="$-"
  after="$(trap -p DEBUG)"
  set -T
  case "$flags" in
    *T*) fail "functrace was turned on by import" ;;
  esac
  [ "$after" = "$before" ]
}

@test "import: a library module loads through its compiled copy when the owner's tree holds one, from its source otherwise, and a path with neither fails naming it" {
  __proj="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$__proj/lib" "$__proj/.ops/__unp@cked__/lib"
  printf 'hello() { printf "source\\n"; }\n' > "$__proj/lib/greet.sh"
  printf 'hello() { printf "compiled\\n"; }\n' > "$__proj/.ops/__unp@cked__/lib/greet.sh"

  PROJ="$__proj" import "$__proj/lib/greet.sh"
  assert_equal "$(hello)" 'compiled'

  rm "$__proj/.ops/__unp@cked__/lib/greet.sh"
  PROJ="$__proj" import "$__proj/lib/greet.sh"
  assert_equal "$(hello)" 'source'

  rm "$__proj/lib/greet.sh"
  run env PROJ="$__proj" bash -c ". '$SHELLOPS_DIR/lib/import.api.sh'; import '$__proj/lib/greet.sh'"
  assert_failure
  assert_output "import: not found: $__proj/lib/greet.sh"
}

@test "import: a plugin and a path outside a library are sourced as given" {
  __proj="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$__proj/lib" "$__proj/elsewhere"
  printf 'plugged() { :; }\n' > "$__proj/lib/thing.gadget.op.sh"
  printf 'outside() { :; }\n' > "$__proj/elsewhere/tool.sh"

  PROJ="$__proj" import "$__proj/lib/thing.gadget.op.sh" "$__proj/elsewhere/tool.sh"
  run command -v plugged
  assert_success
  run command -v outside
  assert_success
}

@test "import__compiled_root and import__compiled_path: an owner's tree is .ops/__unp@cked__ under it, and a library path is placed there, SHELLOPS_DIR before PROJ, and nothing else" {
  import__compiled_root "$SHELLOPS_DIR"
  assert_equal "$__import__compiled_root__path" "$SHELLOPS_DIR/.ops/__unp@cked__"

  import__compiled_path "$SHELLOPS_DIR/lib/git/api.sh"
  assert_equal "$__import__compiled_path__path" "$SHELLOPS_DIR/.ops/__unp@cked__/lib/git/api.sh"

  PROJ="$BATS_TEST_TMPDIR" import__compiled_path "$BATS_TEST_TMPDIR/lib/x.sh"
  assert_equal "$__import__compiled_path__path" "$BATS_TEST_TMPDIR/.ops/__unp@cked__/lib/x.sh"

  import__compiled_path "$SHELLOPS_DIR/test/helpers/setup.bash"
  assert_equal "$__import__compiled_path__path" ""
}
