#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/labels/apply.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# A repo with two explicitly declared areas (alpha, beta), each rooted at its
# own source path under lib/.
make_two_area_proj() {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "areas": {
  "alpha": { "source": "lib/alpha" },
  "beta":  { "source": "lib/beta" }
} } }
JSON
}

# Record every create as one line of its arguments, so a test can read the
# endpoint, the token and the record that went out.
stub_create_log() {
  __labels__establish__send_create() {
    printf '%s\n%s\n%s\n%s\n' "$1" "$2" "$3" "$(json_of "$4")" >> "$TEST_PROJ/created.txt"
  }
}

@test "labels__establish: every touched area is established already -> the set is unchanged, nothing is created" {
  make_two_area_proj
  stub_create_log

  run labels__establish '["lib/alpha/one.sh"]' '["area/alpha","area/beta","area/new"]' "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/alpha","area/beta","area/new"]'
  [ ! -e "$TEST_PROJ/created.txt" ]
}

@test "labels__establish: a touched area the project lacks is created with the sync's colour and description" {
  make_two_area_proj
  stub_create_log

  run --separate-stderr labels__establish '["lib/alpha/one.sh"]' '["area/beta","area/new"]' "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/beta","area/new","area/alpha"]'
  assert_stderr --partial "created area/alpha"

  run sed -n '1p' "$TEST_PROJ/created.txt"; assert_output "https://gitlab.example.com/api/v4"
  run sed -n '2p' "$TEST_PROJ/created.txt"; assert_output "3"
  run sed -n '3p' "$TEST_PROJ/created.txt"; assert_output "secret-token"
  run text_at "$(sed -n '4p' "$TEST_PROJ/created.txt")" .name; assert_output "area/alpha"
  run text_at "$(sed -n '4p' "$TEST_PROJ/created.txt")" .description; assert_output "Source: lib/alpha"
  run text_at "$(sed -n '4p' "$TEST_PROJ/created.txt")" .color; assert_output --regexp '^#[0-9a-fA-F]{6}$'
}

@test "labels__establish: an untouched missing area is left alone" {
  make_two_area_proj
  stub_create_log

  run labels__establish '["lib/alpha/one.sh"]' '["area/alpha","area/new"]' "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/alpha","area/new"]'
  [ ! -e "$TEST_PROJ/created.txt" ]
}

@test "labels__establish: a failed create leaves the label out of the set" {
  make_two_area_proj
  __labels__establish__send_create() { return 1; }

  run --separate-stderr labels__establish '["lib/alpha/one.sh"]' '["area/beta","area/new"]' "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/beta","area/new"]'
  assert_stderr --partial "could not create area/alpha"
}

@test "labels__establish: no areas config -> the set is unchanged" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"
  stub_create_log

  run labels__establish '["README.md"]' '["area/new"]' "https://gitlab.example.com/api/v4" "3" "secret-token"
  assert_success
  assert_struct '["area/new"]'
}
