#!/usr/bin/env bats

# The action dispatcher's bootstrap: .envrc is sourced on every invocation, so
# the toolchain `ops install` provisioned (activated via $PROJ/.opcache/env.sh)
# is on PATH for action scripts even when the environment presets SHELLOPS_DIR,
# as CI job variables do.

setup() {
  PROBE_PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROBE_PROJ/.opcache"
  # shellcheck disable=SC2016  # $PROJ expands when .envrc sources env.sh, not here
  printf 'touch "$PROJ/.opcache/ACTIVATED"\n' > "$PROBE_PROJ/.opcache/env.sh"
}

@test "a preset SHELLOPS_DIR still activates the provisioned toolchain" {
  env -i \
    HOME="$HOME" \
    PATH="$PATH" \
    SHELLOPS_DIR="$BATS_TEST_DIRNAME/.." \
    PROJ="$PROBE_PROJ" \
    "$BATS_TEST_DIRNAME/../action" >/dev/null 2>&1 || true

  [ -f "$PROBE_PROJ/.opcache/ACTIVATED" ]
}

@test "an unset SHELLOPS_DIR is resolved and the toolchain activated" {
  env -i \
    HOME="$HOME" \
    PATH="$PATH" \
    PROJ="$PROBE_PROJ" \
    "$BATS_TEST_DIRNAME/../action" >/dev/null 2>&1 || true

  [ -f "$PROBE_PROJ/.opcache/ACTIVATED" ]
}

# Resolution discriminates an embedded shellops from a stray directory by the
# .envrc inside .ops, probed with a copy of the dispatcher so the fixture owns
# what sits beside it.

@test "a bare .ops directory beside the dispatcher does not capture resolution" {
  FAKE_ROOT="$BATS_TEST_TMPDIR/root"
  mkdir -p "$FAKE_ROOT/.ops"
  cp "$BATS_TEST_DIRNAME/../action" "$FAKE_ROOT/action"
  # shellcheck disable=SC2016  # $PROJ expands when the dispatcher sources .envrc, not here
  printf 'touch "$PROJ/.opcache/SIBLING"\n' > "$FAKE_ROOT/.envrc"

  env -i \
    HOME="$HOME" \
    PATH="$PATH" \
    PROJ="$PROBE_PROJ" \
    "$FAKE_ROOT/action" >/dev/null 2>&1 || true

  [ -f "$PROBE_PROJ/.opcache/SIBLING" ]
}

@test "an embedded shellops at .ops captures resolution" {
  FAKE_ROOT="$BATS_TEST_TMPDIR/consumer"
  mkdir -p "$FAKE_ROOT/.ops"
  cp "$BATS_TEST_DIRNAME/../action" "$FAKE_ROOT/action"
  # shellcheck disable=SC2016  # $PROJ expands when the dispatcher sources .envrc, not here
  printf 'touch "$PROJ/.opcache/EMBEDDED"\n' > "$FAKE_ROOT/.ops/.envrc"

  env -i \
    HOME="$HOME" \
    PATH="$PATH" \
    PROJ="$PROBE_PROJ" \
    "$FAKE_ROOT/action" >/dev/null 2>&1 || true

  [ -f "$PROBE_PROJ/.opcache/EMBEDDED" ]
}
