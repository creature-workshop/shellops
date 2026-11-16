#!/usr/bin/env bats
# Covers the forge facade as a registry: no adaptor in the process until a call
# reaches one, the adaptor a call selects from its options or the environment,
# what an unknown forge and an unimplemented op say, and that a caller's own
# import of an adaptor counts as loaded.
#
# The facade reads SHELLOPS_FORGE at call time, so each case runs in a child
# shell with the variable set on the way in.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
}

# Imports the facade with SHELLOPS_FORGE=$1 and runs $2 against it, with a
# `loaded` helper in scope that prints which adaptors are in the process.
on_forge() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE="$1" bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
loaded() {
  for f in gitlab forgejo github; do
    printf '%s=%s ' "\$f" "\$(forge__adaptor_loaded "\$f")"
  done
  echo
}
$2
EOF
}

@test "forge facade: importing it brings no adaptor into the process" {
  run on_forge gitlab loaded
  assert_success
  assert_output "gitlab=false forgejo=false github=false "
}

@test "forge facade: the first call loads the environment's adaptor and no other" {
  run on_forge forgejo "forge__mention jerrod; loaded"
  assert_success
  assert_line "@jerrod"
  assert_line "gitlab=false forgejo=true github=false "
}

@test "forge facade: a call names its forge in the options and reaches that adaptor" {
  # gitlab is the environment's forge; the options ask forgejo, whose endpoint
  # the request log shows.
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run --separate-stderr on_forge gitlab '
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue "{\"number\":7}"
forge__get_review "{\"forge\":\"forgejo\",\"owner\":\"a\",\"repo\":\"b\",\"review_number\":\"7\",\"token\":\"x\"}" >/dev/null
http_mock_request_log
'
  assert_success
  assert_output "GET https://staging.creature-workshop.com/api/v1/repos/a/b/pulls/7"
}

@test "forge facade: a call whose first argument is not a struct takes the environment's forge" {
  run on_forge forgejo 'forge__review_ref 12'
  assert_success
  assert_output "#12"
}

@test "forge facade: the forge name in the options is read case-insensitively" {
  run on_forge gitlab 'forge__api_base "{\"forge\":\"GitHub\"}"; loaded'
  assert_success
  assert_line "https://api.github.com"
  assert_line "gitlab=false forgejo=false github=true "
}

@test "forge facade: a forge the registry does not hold fails naming the ones it does" {
  run on_forge gitlab 'forge__get_review "{\"forge\":\"bitbucket\"}"'
  assert_failure
  assert_output --partial "Unknown forge 'bitbucket'. Registered: gitlab, forgejo, github."
}

@test "forge facade: an op the named adaptor lacks fails naming the op" {
  # Every shipped adaptor carries the whole contract, so the gap is staged: an
  # adaptor that is in the process (its api_base mark) without the op.
  run on_forge gitlab 'github_api_base() { :; }; forge__get_review "{\"forge\":\"github\"}"'
  assert_failure
  assert_output --partial "The github adaptor does not implement get_review."
}

@test "forge facade: an unknown SHELLOPS_FORGE fails at the call, not at import" {
  run on_forge bitbucket 'echo imported; forge__mention jerrod'
  assert_failure
  assert_line "imported"
  assert_output --partial "Unknown forge 'bitbucket'"
}

@test "forge facade: an adaptor a caller imported itself counts as loaded" {
  # shellcheck disable=SC2016  # the $-expression is for the child shell
  run on_forge gitlab 'import "$SHELLOPS_DIR/lib/github/api.sh"; loaded'
  assert_success
  assert_output "gitlab=false forgejo=false github=true "
}

@test "forge__load_adaptor: loads once and leaves a loaded adaptor alone" {
  # A function defined after the first load survives the second call: the
  # adaptor file is not sourced again over it.
  run on_forge gitlab '
forge__load_adaptor gitlab
gitlab_mention() { echo "stubbed"; }
forge__load_adaptor gitlab
forge__mention jerrod
'
  assert_success
  assert_output "stubbed"
}

@test "forge__adaptor_ids: names the three adaptors" {
  run on_forge gitlab 'forge__adaptor_ids'
  assert_success
  assert_output $'gitlab\nforgejo\ngithub'
}

@test "forge facade: an adaptor loads through its @forge contract, its methods re-homed" {
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge gitlab '
for f in github forgejo gitlab; do
  forge__load_adaptor "$f"
  command -v "${f}_api_base" >/dev/null && echo "${f}_api_base: yes"
  command -v "@forge.$f" >/dev/null && echo "@forge.$f: declared"
done
command -v @api_base >/dev/null && echo "@api_base: still here" || echo "@api_base: gone"
'
  assert_success
  assert_line "github_api_base: yes"
  assert_line "@forge.github: declared"
  assert_line "forgejo_api_base: yes"
  assert_line "@forge.forgejo: declared"
  assert_line "gitlab_api_base: yes"
  assert_line "@forge.gitlab: declared"
  assert_line "@api_base: gone"
}
