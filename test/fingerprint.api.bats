#!/usr/bin/env bats

# Covers lib/fingerprint/api.sh: that a secret is reported because a module that
# reads it was sourced, that a fallback chain names the variable it resolved to,
# and that a report says a name once however many modules read it.
#
# A declaration fires as its module is sourced, so every case here runs a
# step -- a child shell that imports modules the way a job's step would -- and
# reads what that step reported.

setup() {
  load helpers/setup.bash

  OUTDIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$OUTDIR"
}

# Runs a step that imports the space-separated modules in $1, named relative to
# SHELLOPS_DIR, with the environment given as leading VAR=value arguments.
# Prints what that step reported.
step() {
  modules="$1"
  shift

  env -u LINEAR_API_KEY -u FORGE_ADMIN_TOKEN -u FORGE_PR_TOKEN \
    -u FORGE_TOKEN -u GITLAB_TOKEN -u CI_JOB_TOKEN -u SHELLOPS_FORGE \
    -u FINGERPRINT_VARS -u FINGERPRINT_OUT -u FINGERPRINT_DEFER \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    "$@" \
    bash -euo pipefail <<EOF 2>&1
source "\$SHELLOPS_DIR/.envrc"
for module in $modules; do
  import "\$SHELLOPS_DIR/\$module"
done
EOF
}

@test "a secret is reported because the module reading it was sourced" {
  run step 'lib/linear/api.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    LINEAR_API_KEY="lin_api_abc"

  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^LINEAR_API_KEY set len=11 sha256=[0-9a-f]{12} scheme=lin_$'
}

@test "a secret no sourced module reads is not reported" {
  run step 'lib/forge/api.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    LINEAR_API_KEY="lin_api_abc"

  [ "$status" -eq 0 ]
  refute_output --partial 'LINEAR_API_KEY'
  assert_output --partial 'FORGE_ADMIN_TOKEN unset'
}

@test "a report goes nowhere when nothing is collecting one" {
  run step 'lib/linear/api.sh' LINEAR_API_KEY="lin_api_abc"

  [ "$status" -eq 0 ]
  assert_output ''
}

@test "a fallback chain marks the name it resolved to" {
  run step 'lib/labels/apply.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    GITLAB_TOKEN="" \
    FORGE_PR_TOKEN="glpat-abc" \
    CI_JOB_TOKEN="jobtoken"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'GITLAB_TOKEN empty'
  echo "$output" | grep -E '^FORGE_PR_TOKEN set .* used$'
  echo "$output" | grep -E '^CI_JOB_TOKEN set len=8 sha256=[0-9a-f]{12} scheme=none$'
}

@test "a chain nothing supplies marks nothing" {
  run step 'lib/labels/apply.sh' FINGERPRINT_OUT="$OUTDIR/fp"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'GITLAB_TOKEN unset'
  [ "$(printf '%s\n' "$output" | grep -c ' used$' || true)" -eq 0 ]
}

@test "two modules reading one name report it once" {
  run step 'lib/labels/apply.sh lib/testing/dispatch.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    FORGE_PR_TOKEN="glpat-abc"

  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c '^FORGE_PR_TOKEN ' || true)" -eq 1 ]
  [ "$(grep -c '^FORGE_PR_TOKEN ' "$OUTDIR/fp")" -eq 1 ]
}

@test "a name an earlier report carried is not reported again" {
  run env -u FORGE_ADMIN_TOKEN -u FORGE_PR_TOKEN -u FORGE_TOKEN \
    -u FINGERPRINT_VARS -u FINGERPRINT_OUT \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FINGERPRINT_DEFER=true \
    FORGE_PR_TOKEN="glpat-abc" \
    bash -euo pipefail <<'EOF' 2>&1
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
fingerprint__report
fingerprint__secret FORGE_PR_TOKEN
fingerprint__report
EOF

  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c '^FORGE_PR_TOKEN ' || true)" -eq 1 ]
}

@test "a non-secret input is reported as its value, a secret as its digest" {
  run step 'lib/forge/api.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    SHELLOPS_FORGE="forgejo" \
    FORGE_PR_TOKEN="glpat-abc"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'SHELLOPS_FORGE set len=7 value=forgejo'
  echo "$output" | grep -E '^FORGE_PR_TOKEN set len=9 sha256=[0-9a-f]{12} scheme=glpat-$'
}

@test "an unset input names the default its reader falls back to" {
  run step 'lib/forge/api.sh' FINGERPRINT_OUT="$OUTDIR/fp"

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'SHELLOPS_FORGE unset default=gitlab'
}

@test "an input default is bound so later readers see it" {
  run env -u SHELLOPS_FORGE -u FINGERPRINT_OUT -u FINGERPRINT_DEFER \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    bash -euo pipefail <<'EOF' 2>&1
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
printenv SHELLOPS_FORGE
EOF

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'gitlab'
}

@test "an input default does not overwrite a supplied value" {
  run env -u FINGERPRINT_OUT -u FINGERPRINT_DEFER \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    SHELLOPS_FORGE=forgejo \
    bash -euo pipefail <<'EOF' 2>&1
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
printenv SHELLOPS_FORGE
EOF

  [ "$status" -eq 0 ]
  echo "$output" | grep -qx 'forgejo'
}

@test "a secret declared with a default is refused" {
  run env -u FINGERPRINT_OUT -u FINGERPRINT_DEFER \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FINGERPRINT_DEFER=true \
    bash -euo pipefail <<'EOF' 2>&1
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/fingerprint/api.sh"
fingerprint__secret FORGE_PR_TOKEN=glpat-abc
EOF

  [ "$status" -ne 0 ]
  echo "$output" | grep -qF 'a secret takes no default'
}

@test "the baseline naming a token first does not cost a chain its marker" {
  run env -u FORGE_ADMIN_TOKEN -u FORGE_TOKEN -u GITLAB_TOKEN -u CI_JOB_TOKEN \
    -u FINGERPRINT_VARS -u FINGERPRINT_OUT \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FINGERPRINT_DEFER=true \
    FORGE_PR_TOKEN="glpat-abc" \
    bash -euo pipefail <<'EOF' 2>&1
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/labels/apply.sh"
fingerprint__report
EOF

  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^FORGE_PR_TOKEN set .* used$'
  [ "$(printf '%s\n' "$output" | grep -c '^FORGE_PR_TOKEN ' || true)" -eq 1 ]
}

@test "a chain collected after a bare name says so on a line of its own" {
  run step 'lib/forge/api.sh lib/labels/apply.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    FORGE_PR_TOKEN="glpat-abc"

  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^FORGE_PR_TOKEN set .* used$'
  [ "$(grep -c '^FORGE_PR_TOKEN ' "$OUTDIR/fp")" -eq 2 ]
}

@test "a chain read only through a longer one still names its own winner" {
  run step 'lib/testing/dispatch.sh' \
    FINGERPRINT_OUT="$OUTDIR/fp" \
    FORGE_TOKEN="glpat-read"

  [ "$status" -eq 0 ]
  echo "$output" | grep -E '^FORGE_TOKEN set .* used$'
  echo "$output" | grep -qx 'GITLAB_TOKEN unset'
}
