#!/usr/bin/env bats
# Covers lib/terraform/api.sh with the terraform binary stubbed: whether it
# is on PATH, the backend credentials handed through the environment, and
# the init, plan and apply invocations.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/terraform/api.sh"

  LOG="$BATS_TEST_TMPDIR/log"
  : > "$LOG"
  export LOG
}

# A terraform that records its arguments.
terraform() {
  printf 'terraform %s\n' "$*" >> "$LOG"
}

@test "terraform__available: true when terraform is on PATH" {
  run terraform__available
  assert_success
  assert_output "true"
}

@test "terraform__http_credentials: exports the user and the password the http backend reads" {
  terraform__http_credentials blizz secret

  assert_equal "$TF_HTTP_USERNAME" blizz
  assert_equal "$TF_HTTP_PASSWORD" secret
  assert_equal "$(bash -c 'printf "%s:%s" "$TF_HTTP_USERNAME" "$TF_HTTP_PASSWORD"')" blizz:secret
}

@test "terraform__init_http_backend: initialises the directory against the address, locked beside it" {
  run terraform__init_http_backend /work/infra https://gl/api/v4/projects/1/terraform/state/repo
  assert_success

  run cat "$LOG"
  assert_output "terraform -chdir=/work/infra init -input=false -reconfigure -backend-config=address=https://gl/api/v4/projects/1/terraform/state/repo -backend-config=lock_address=https://gl/api/v4/projects/1/terraform/state/repo/lock -backend-config=unlock_address=https://gl/api/v4/projects/1/terraform/state/repo/lock -backend-config=lock_method=POST -backend-config=unlock_method=DELETE"
}

@test "terraform__plan / terraform__apply: run over the directory, taking no input" {
  terraform__plan /work/infra
  terraform__apply /work/infra

  run cat "$LOG"
  assert_line --index 0 "terraform -chdir=/work/infra plan -input=false"
  assert_line --index 1 "terraform -chdir=/work/infra apply -input=false -auto-approve"
}
