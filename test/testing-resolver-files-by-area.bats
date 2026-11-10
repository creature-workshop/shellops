#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/resolver.sh"
}

@test "files_by_area: keys each file by every area covering it" {
  run testing__files_by_area \
    '["src/gl/a.test.ts", "src/app/b.test.ts", "src/gl/deep/c.test.ts"]' \
    '{"panorama": ["src/gl"], "app": ["src/app"]}'
  assert_success
  assert_struct '{"panorama":["src/gl/a.test.ts","src/gl/deep/c.test.ts"],"app":["src/app/b.test.ts"]}'
}

@test "files_by_area: a file under two areas lands in both" {
  run testing__files_by_area \
    '["src/gl/a.test.ts"]' \
    '{"panorama": ["src/gl"], "all": ["src"]}'
  assert_success
  assert_struct '{"panorama":["src/gl/a.test.ts"],"all":["src/gl/a.test.ts"]}'
}

@test "files_by_area: drops files no area covers" {
  run testing__files_by_area \
    '["tools/scratch.test.ts"]' \
    '{"panorama": ["src/gl"]}'
  assert_success
  assert_struct '{"panorama":[]}'
}

@test "files_by_area: empty file list keeps every area, empty" {
  run testing__files_by_area '[]' '{"panorama": ["src/gl"]}'
  assert_success
  assert_struct '{"panorama":[]}'
}
