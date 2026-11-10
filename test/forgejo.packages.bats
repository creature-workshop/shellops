#!/usr/bin/env bats
# Covers forgejo__upload_package_file: the request that puts a file into the
# generic package registry, the file it sends, and the 409 a rerun reads as
# already there.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  export FORGEJO_API_BASE=https://forgejo.test
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/forgejo/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  FILE="$BATS_TEST_TMPDIR/tool-1.0.0.tar.gz"
  printf 'bytes\n' > "$FILE"
  OPTS="$(jq -cn --arg path "$FILE" '{owner:"o",package:"tool",version:"1.0.0",filename:"tool-1.0.0.tar.gz",filepath:$path,token:"t"}')"
}

@test "forgejo__upload_package_file: puts the file under the owner, package and version" {
  http_mock_enqueue '{}'

  run --separate-stderr forgejo__upload_package_file "$OPTS"
  assert_success
  assert_output true

  run http_mock_request_log
  assert_output "PUT https://forgejo.test/api/packages/o/generic/tool/1.0.0/tool-1.0.0.tar.gz"
  assert_equal "$(cat "$(http_mock_last_upload)")" "bytes"
}

@test "forgejo__upload_package_file: a file the registry already holds is false, not a failure" {
  http_mock_enqueue_error 409 '{"message":"file already exists"}'

  run --separate-stderr forgejo__upload_package_file "$OPTS"
  assert_success
  assert_output false
}

@test "forgejo__upload_package_file: any other refusal fails with the request's message" {
  http_mock_enqueue_error 500 '{"message":"boom"}'

  run --separate-stderr forgejo__upload_package_file "$OPTS"
  assert_failure
  grep -q "last status 500" <<< "$stderr"
}

@test "forgejo__upload_package_file: without a file or a package it fails before asking" {
  run --separate-stderr forgejo__upload_package_file "$(jq -c '.filename = ""' <<< "$OPTS")"
  assert_failure
  grep -q "no filename for" <<< "$stderr"

  run --separate-stderr forgejo__upload_package_file "$(jq -c '.version = ""' <<< "$OPTS")"
  assert_failure
  grep -q "no version for tool-1.0.0.tar.gz" <<< "$stderr"

  run http_mock_request_log
  assert_output ""
}

@test "forgejo__publish_package_files: publishes each file under its base name and counts what the registry already held" {
  OTHER="$BATS_TEST_TMPDIR/tool-1.0.0-other.tar.gz"
  printf 'other\n' > "$OTHER"
  http_mock_enqueue '{}'
  http_mock_enqueue_error 409 '{"message":"file already exists"}'

  @arr at1 "$FILE" "$OTHER"
  run --separate-stderr forgejo__publish_package_files "$(jq -c 'del(.filename, .filepath)' <<< "$OPTS")" "$at1"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"uploaded":1,"present":1}'
  grep -q "tool-1.0.0-other.tar.gz is already in the registry" <<< "$stderr"

  run http_mock_request_log
  assert_line --index 0 "PUT https://forgejo.test/api/packages/o/generic/tool/1.0.0/tool-1.0.0.tar.gz"
  assert_line --index 1 "PUT https://forgejo.test/api/packages/o/generic/tool/1.0.0/tool-1.0.0-other.tar.gz"
}

@test "forgejo__publish_package_files: a refused upload fails the publish" {
  http_mock_enqueue_error 500 '{"message":"boom"}'

  @arr at2 "$FILE"
  run --separate-stderr forgejo__publish_package_files "$(jq -c 'del(.filename, .filepath)' <<< "$OPTS")" "$at2"
  assert_failure
}
