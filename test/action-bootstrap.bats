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
