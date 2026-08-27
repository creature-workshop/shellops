#!/usr/bin/env bats

# Covers cli/fingerprint-env: the forge baseline it reports, FINGERPRINT_VARS
# extras, unset/empty/set shapes, scheme prefixes, and FINGERPRINT_OUT. Invokes
# the script as a process, since only an exported variable is visible to it.

bats_require_minimum_version 1.5.0

REPO="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
CLI="$REPO/cli/fingerprint-env"

setup() {
  OUTDIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$OUTDIR"
}

# Runs its arguments with every name any of these cases names unset, so a name
# is only set when a test sets it. Leading VAR=value arguments become the
# environment.
scrubbed() {
  env -u LINEAR_API_KEY -u LINEAR_API_ADMIN_KEY \
    -u FORGE_ADMIN_TOKEN -u FORGE_PR_TOKEN \
    -u BLIZZ_TOKEN -u BLIZZ_PR_TOKEN -u SHELLOPS_FORGE \
    -u FINGERPRINT_VARS -u FINGERPRINT_OUT -u FINGERPRINT_DEFER \
    SHELLOPS_DIR="$REPO" \
    "$@"
}

fingerprint() {
  scrubbed "$@" "$CLI"
}

# How many lines of <text> match <pattern>. A `!` negation would not fail a bats
# test unless it were the last command in the body.
matches() {
  printf '%s\n' "$1" | grep -c "$2" || true
}

@test "the baseline is the forge and its two tokens, unset" {
  run fingerprint
  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'FORGE_ADMIN_TOKEN unset'
  echo "$output" | grep -qx 'FORGE_PR_TOKEN unset'
  echo "$output" | grep -qx 'SHELLOPS_FORGE unset default=gitlab'
}

@test "a non-secret input reports its value rather than a digest of it" {
  run fingerprint SHELLOPS_FORGE=forgejo
  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'SHELLOPS_FORGE set len=7 value=forgejo'
}

@test "a secret no module the run loads reads is not in the baseline" {
  run fingerprint
  [ "$status" -eq 0 ]
  [ "$(matches "$output" '^LINEAR_API_KEY ')" -eq 0 ]
  [ "$(matches "$output" '^BLIZZ_TOKEN ')" -eq 0 ]
}

@test "empty is distinct from unset" {
  run fingerprint FORGE_PR_TOKEN=""
  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'FORGE_PR_TOKEN empty'
}

@test "a Linear token reports length, digest, and scheme" {
  run fingerprint FINGERPRINT_VARS="LINEAR_API_KEY" LINEAR_API_KEY="lin_api_fKbgdTESTTOKEN"
  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^LINEAR_API_KEY set len=22 sha256=[0-9a-f]{12} scheme=lin_$'
}

@test "digest matches sha256-12 of the raw value" {
  val="lin_api_fKbgdTESTTOKEN"
  expect="$(printf '%s' "$val" | sha256sum | cut -c1-12)"
  run fingerprint FINGERPRINT_VARS="LINEAR_API_KEY" LINEAR_API_KEY="$val"
  echo "$output" | grep -q "sha256=$expect"
}

@test "FINGERPRINT_VARS extends the baseline" {
  run fingerprint FINGERPRINT_VARS="CARGO_REGISTRY_TOKEN" CARGO_REGISTRY_TOKEN="abc"
  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^CARGO_REGISTRY_TOKEN set len=3 sha256=[0-9a-f]{12} scheme=none$'
}

@test "a name a module already declared is not printed twice" {
  run fingerprint FINGERPRINT_VARS="FORGE_PR_TOKEN" FORGE_PR_TOKEN="glpat-x"
  [ "$status" -eq 0 ]
  [ "$(matches "$output" '^FORGE_PR_TOKEN ')" -eq 1 ]
}

@test "padding between names is not a finding" {
  run fingerprint FINGERPRINT_VARS="  OK_NAME   OTHER_NAME  " OK_NAME="x" OTHER_NAME="y"
  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^OK_NAME set '
  echo "$output" | grep -E '^OTHER_NAME set '
  [ "$(matches "$output" 'not a variable name')" -eq 0 ]
}

@test "invalid extra names are skipped with a warning" {
  run fingerprint FINGERPRINT_VARS='not-a-name OK_NAME' OK_NAME="x"
  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^OK_NAME set '
  echo "$output" | grep -q 'not a variable name, skipping: not-a-name'
  [ "$(matches "$output" '^not-a-name ')" -eq 0 ]
}

@test "FINGERPRINT_OUT receives the same lines" {
  run fingerprint \
    FINGERPRINT_OUT="$OUTDIR/nested/fp" \
    FINGERPRINT_VARS="LINEAR_API_KEY" \
    LINEAR_API_KEY="lin_api_x"
  [ "$status" -eq 0 ]
  [ -f "$OUTDIR/nested/fp" ]
  grep -E '^LINEAR_API_KEY set len=9 sha256=[0-9a-f]{12} scheme=lin_$' "$OUTDIR/nested/fp"
}

@test "a second run adds to FINGERPRINT_OUT rather than replacing it" {
  run fingerprint FINGERPRINT_OUT="$OUTDIR/fp" FORGE_ADMIN_TOKEN="glpat-first"
  [ "$status" -eq 0 ]

  run fingerprint \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    FORGE_ADMIN_TOKEN="glpat-first" \
    FINGERPRINT_VARS="OK_NAME" \
    OK_NAME="x"
  [ "$status" -eq 0 ]

  out="$(cat "$OUTDIR/fp")"
  [ "$(matches "$out" '^FORGE_ADMIN_TOKEN ')" -eq 1 ]
  [ "$(matches "$out" '^OK_NAME ')" -eq 1 ]
}

@test "the scheme is read off the first delimiter, whichever it is" {
  run fingerprint \
    FINGERPRINT_VARS="GH_TOKEN CURSOR_KEY OTHER_KEY" \
    GH_TOKEN="ghp_abc" \
    CURSOR_KEY="crsr_abc" \
    OTHER_KEY="7700915b249d" \
    FORGE_PR_TOKEN="glpat-abc"
  echo "$output" | grep -E '^GH_TOKEN .* scheme=ghp_$'
  echo "$output" | grep -E '^CURSOR_KEY .* scheme=crsr_$'
  echo "$output" | grep -E '^OTHER_KEY .* scheme=none$'
  echo "$output" | grep -E '^FORGE_PR_TOKEN .* scheme=glpat-$'
}

@test "a delimiter past the twelfth character is not a scheme" {
  run fingerprint FINGERPRINT_VARS="LONG_KEY" LONG_KEY="abcdefghijklm_nop"
  echo "$output" | grep -E '^LONG_KEY .* scheme=none$'
}

@test "--help prints usage without fingerprinting" {
  run scrubbed "$CLI" --help
  [ "$status" -eq 0 ]
  echo "$output" | grep -q 'Usage: ops fingerprint-env'
  [ "$(matches "$output" '^FORGE_ADMIN_TOKEN ')" -eq 0 ]
}

# The help quotes the fingerprints of three sample values, which a change to the
# line format would leave stale. Each is re-derived from the sample it names and
# looked for in the help, so the examples fail rather than mislead.
@test "the help's example lines are the ones the tool prints" {
  run scrubbed "$CLI" --help
  [ "$status" -eq 0 ]
  help="$output"

  run fingerprint \
    FORGE_ADMIN_TOKEN='glpat-3xAmPl3t0k3nV4lu3' \
    FORGE_PR_TOKEN='glpat-abc' \
    SHELLOPS_FORGE='forgejo' \
    FINGERPRINT_VARS='CI_JOB_TOKEN' \
    CI_JOB_TOKEN='jobtoken'
  [ "$status" -eq 0 ]

  for name in FORGE_ADMIN_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN SHELLOPS_FORGE; do
    printf '%s\n' "$help" \
      | grep -qF "$(printf '%s\n' "$output" | grep "^$name set ")"
  done

  run fingerprint
  [ "$status" -eq 0 ]
  printf '%s\n' "$help" \
    | grep -qF "$(printf '%s\n' "$output" | grep '^SHELLOPS_FORGE unset ')"
}
