#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/digest/api.sh"
}

@test "digest__sha256: prints the digests FIPS 180-4 gives for its example messages" {
  [ "$(bytes__of_text abc | digest__sha256)" = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" ]
  [ "$(bytes__of_text abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq | digest__sha256)" = "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1" ]
}

@test "digest__sha256: prints the digest of an empty message" {
  [ "$(bytes__of_text '' | digest__sha256)" = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" ]
}

@test "digest__sha256: agrees with sha256sum at every length around a block boundary" {
  for length in 55 56 57 63 64 65 119 120 128; do
    message="$(printf 'a%.0s' $(seq 1 "$length"))"
    expected="$(printf '%s' "$message" | sha256sum | cut -d' ' -f1)"
    [ "$(bytes__of_text "$message" | digest__sha256)" = "$expected" ] || fail "differs at $length bytes"
  done
}

@test "digest__sha256: agrees with sha256sum on a file of every byte value" {
  for value in $(seq 0 255); do
    # shellcheck disable=SC2059  # the format is one octal escape
    printf "\\$(printf '%03o' "$value")"
  done > "$BATS_TEST_TMPDIR/data"
  expected="$(sha256sum "$BATS_TEST_TMPDIR/data" | cut -d' ' -f1)"

  [ "$(bytes__of_file "$BATS_TEST_TMPDIR/data" | digest__sha256)" = "$expected" ]
}

@test "digest__hmac_sha256: prints the digest RFC 4231 gives for its second test case" {
  run digest__hmac_sha256 Jefe < <(bytes__of_text 'what do ya want for nothing?')
  assert_success
  assert_output "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"
}

@test "digest__hmac_sha256: hashes a key longer than a block before it uses it" {
  key="$(printf 'k%.0s' $(seq 1 100))"
  run digest__hmac_sha256 "$key" < <(bytes__of_text 'a message')
  assert_success
  assert_output "3f35f6143884eb3cbd8e81f8c6e9e1c41bd45de9ea67a417508cb965dc781dd2"
}

@test "digest__hmac_sha256: takes an empty key and an empty message" {
  run digest__hmac_sha256 '' < <(bytes__of_text abc)
  assert_output "fd7adb152c05ef80dccf50a1fa4c05d5a3ec6da95575fc312ae7c5d091836351"

  run digest__hmac_sha256 key < /dev/null
  assert_output "5d5d139563c95b5967b9bd9a8c9b233a9dedb45072794cd232dc1b74832607d0"
}

@test "digest__hmac_sha256: its digest converts to the base64 a signature header carries" {
  digest="$(bytes__of_text abc | digest__hmac_sha256 key)"
  [ "$(bytes__of_hex "$digest" | bytes__base64)" = "nBluMtwBdfhvSxy4konWYZ3mvuaZ5MN45oMJ7Zehpqs=" ]
}
