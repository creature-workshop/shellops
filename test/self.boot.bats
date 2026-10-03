#!/usr/bin/env bats
# shellcheck disable=SC2016  # the asserted lines are the boot's own $here and $@, unexpanded
# lib/self/boot: a boot renders from the template with the vendored path
# filled in and carries no seed; each seed reads back from a boot written
# before the seeds moved into the lock, and from nothing else; a write
# leaves an executable boot in place, leaves a boot that already reads so
# untouched, and rewrites one whose shape drifted; and a rendered boot
# fetches the submodule where it mounts and hands off to init there with
# its arguments.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/boot.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__boot__render: the template with the vendored path filled in, no seed, and nothing left to fill" {
  run self__boot__render shell/.ops
  assert_success
  assert_line --index 0 "#!/bin/sh"
  refute_output --partial "SHELLOPS_DOC_SEED"
  assert_line "git -C \"\$here\" submodule update --init -- 'shell/.ops'"
  assert_line 'exec "$here/shell/.ops/init" "$@"'
  refute_output --partial "@@"
}

@test "self__boot__doc_seed and self__boot__line_seed: read the seeds a boot written before the lock took them carries, and print nothing for an owner with no boot or a boot with none" {
  run self__boot__doc_seed "$OWNER"
  assert_success
  assert_output ""

  mkdir -p "$OWNER/.ops"
  self__boot__render shell/.ops > "$OWNER/.ops/boot"
  run self__boot__line_seed "$OWNER"
  assert_success
  assert_output ""

  printf '#!/bin/sh\nSHELLOPS_DOC_SEED=335499942\nSHELLOPS_LINE_SEED=2931084477\nexec old\n' > "$OWNER/.ops/boot"
  assert_equal "$(self__boot__doc_seed "$OWNER")" 335499942
  assert_equal "$(self__boot__line_seed "$OWNER")" 2931084477
}

@test "self__boot__write: writes an executable boot, leaves one that already reads so untouched, and rewrites one whose shape drifted" {
  run self__boot__write "$OWNER" shell/.ops
  assert_success
  assert_output --partial "wrote .ops/boot"
  assert [ -x "$OWNER/.ops/boot" ]
  assert_equal "$(self__boot__doc_seed "$OWNER")" ""

  touch -t 200001010000 "$OWNER/.ops/boot"
  touch "$BATS_TEST_TMPDIR/after"
  run self__boot__write "$OWNER" shell/.ops
  assert_success
  assert_output --partial ".ops/boot is current"
  assert [ ! "$OWNER/.ops/boot" -nt "$BATS_TEST_TMPDIR/after" ]

  printf '#!/bin/sh\nSHELLOPS_DOC_SEED=42\nSHELLOPS_LINE_SEED=43\nexec old\n' > "$OWNER/.ops/boot"
  run self__boot__write "$OWNER" shell/.ops
  assert_success
  assert_output --partial "wrote .ops/boot"
  run grep -q 'exec old' "$OWNER/.ops/boot"
  assert_failure
  assert_equal "$(self__boot__doc_seed "$OWNER")" ""
  run find "$OWNER/.ops" -name 'boot.*'
  assert_output ""
}

@test "a rendered boot fetches the submodule where it mounts and hands off to init there with its arguments" {
  mkdir -p "$OWNER/shell/.ops" "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nprintf "init %%s\\n" "$*"\n' > "$OWNER/shell/.ops/init"
  chmod +x "$OWNER/shell/.ops/init"
  printf '#!/bin/sh\nprintf "git %%s\\n" "$*" >> "%s/git.log"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
  self__boot__write "$OWNER" shell/.ops >/dev/null

  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" "$OWNER/.ops/boot" --no-install
  assert_success
  assert_output "init --no-install"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/git.log")" "git -C $OWNER submodule update --init -- shell/.ops"
}
