#!/usr/bin/env bats
# Covers lib/gitlab/terraform_state.sh: the address of the state GitLab
# manages for a project, with the project path encoded as the REST API takes
# it.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/gitlab/terraform_state.sh"
}

@test "gitlab__terraform_state__address: the state's address, the project path encoded" {
  run gitlab__terraform_state__address gitlab.example.com group/sub/repo repo
  assert_success
  assert_output "https://gitlab.example.com/api/v4/projects/group%2Fsub%2Frepo/terraform/state/repo"
}

@test "gitlab__terraform_state__address: a top-level project encodes one slash" {
  run gitlab__terraform_state__address gitlab.example.com ksoft/shellops shellops
  assert_success
  assert_output "https://gitlab.example.com/api/v4/projects/ksoft%2Fshellops/terraform/state/shellops"
}
