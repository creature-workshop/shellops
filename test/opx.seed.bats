#!/usr/bin/env bats
# Covers lib/opx/seed.sh: opx__seed__of_owner reads the doc seed of the
# owner that PROJ names, and opx__seed__mint prints a new seed.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/opx/seed.sh"
}

# Makes PROJ an owner whose boot has <seed> as its doc seed.
owner_with_seed() {
  PROJ="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$PROJ/.ops"
  printf 'SHELLOPS_DOC_SEED=%s\n' "$1" > "$PROJ/.ops/boot"
}

@test "opx__seed__of_owner: prints the seed in the owner's boot, and nothing for an owner with no boot" {
  PROJ="$BATS_TEST_TMPDIR/owner"
  assert_equal "$(opx__seed__of_owner)" ""

  owner_with_seed 22
  assert_equal "$(opx__seed__of_owner)" 22
}

@test "opx__seed__mint: prints a number, and a different number on the next call" {
  run opx__seed__mint
  assert_output --regexp '^[0-9]+$'
  [ "$(opx__seed__mint)" != "$(opx__seed__mint)" ]
}
