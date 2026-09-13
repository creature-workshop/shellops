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
