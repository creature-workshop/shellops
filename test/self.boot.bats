#!/usr/bin/env bats
# shellcheck disable=SC2016  # the asserted lines are the boot's own $here and $@, unexpanded
# lib/self/boot: a boot renders from the template with the two seeds and the
# vendored path filled in; each seed reads back from a standing boot and from
# nothing else; a write leaves an executable boot in place, leaves a boot
# that already reads so untouched, and rewrites one whose shape drifted with
# its seeds kept; and a rendered boot fetches the submodule where it mounts
# and hands off to init there with its arguments.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/boot.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__boot__render: the template with the seeds and the vendored path filled in, and nothing left to fill" {
  run self__boot__render 42 43 shell/.ops
  assert_success
  assert_line --index 0 "#!/bin/sh"
  assert_line "SHELLOPS_DOC_SEED=42"
  assert_line "SHELLOPS_LINE_SEED=43"
  assert_line "git -C \"\$here\" submodule update --init -- 'shell/.ops'"
  assert_line 'exec "$here/shell/.ops/init" "$@"'
  refute_output --partial "@@"
}

@test "self__boot__doc_seed and self__boot__line_seed: read the seeds a boot carries, and print nothing for an owner with no boot or a boot with no seeds" {
  run self__boot__doc_seed "$OWNER"
  assert_success
  assert_output ""

  mkdir -p "$OWNER/.ops"
  printf '#!/bin/sh\nexec true\n' > "$OWNER/.ops/boot"
  run self__boot__line_seed "$OWNER"
  assert_success
  assert_output ""

  self__boot__render 335499942 2931084477 shell/.ops > "$OWNER/.ops/boot"
  assert_equal "$(self__boot__doc_seed "$OWNER")" 335499942
  assert_equal "$(self__boot__line_seed "$OWNER")" 2931084477
}

@test "self__boot__write: writes an executable boot carrying the seeds, leaves one that already reads so untouched, and rewrites one whose shape drifted" {
  run self__boot__write "$OWNER" shell/.ops 42 43
  assert_success
  assert_output --partial "wrote .ops/boot"
  assert [ -x "$OWNER/.ops/boot" ]
  assert_equal "$(self__boot__doc_seed "$OWNER")" 42
  assert_equal "$(self__boot__line_seed "$OWNER")" 43

  touch -t 200001010000 "$OWNER/.ops/boot"
  touch "$BATS_TEST_TMPDIR/after"
  run self__boot__write "$OWNER" shell/.ops 42 43
  assert_success
  assert_output --partial ".ops/boot is current"
  assert [ ! "$OWNER/.ops/boot" -nt "$BATS_TEST_TMPDIR/after" ]

  printf '#!/bin/sh\nSHELLOPS_DOC_SEED=42\nSHELLOPS_LINE_SEED=43\nexec old\n' > "$OWNER/.ops/boot"
  run self__boot__write "$OWNER" shell/.ops 42 43
  assert_success
  assert_output --partial "wrote .ops/boot"
  run grep -q 'exec old' "$OWNER/.ops/boot"
  assert_failure
  assert_equal "$(self__boot__doc_seed "$OWNER")" 42
  run find "$OWNER/.ops" -name 'boot.*'
  assert_output ""
}

@test "a rendered boot fetches the submodule where it mounts and hands off to init there with its arguments" {
  mkdir -p "$OWNER/shell/.ops" "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nprintf "init %%s\\n" "$*"\n' > "$OWNER/shell/.ops/init"
  chmod +x "$OWNER/shell/.ops/init"
  printf '#!/bin/sh\nprintf "git %%s\\n" "$*" >> "%s/git.log"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
  self__boot__write "$OWNER" shell/.ops 42 43 >/dev/null

  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" "$OWNER/.ops/boot" --no-install
  assert_success
  assert_output "init --no-install"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/git.log")" "git -C $OWNER submodule update --init -- shell/.ops"
}
