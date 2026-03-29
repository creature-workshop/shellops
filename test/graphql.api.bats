#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

@test "graphql variables: fourth arg {} must not expand to {}}" {
  run bash -euo pipefail <<'EOF'
__graphql_api__EMPTY_VARS='{}'
g() {
  local variables="${4:-$__graphql_api__EMPTY_VARS}"
  jq -e 'type == "object" and length == 0' <<< "$variables"
}
g a b c
g a b c '{}'
EOF
  assert_success
}

@test "graphql variables: broken default pattern mangles fourth arg {}" {
  run bash -euo pipefail <<'EOF'
bad() {
  local variables="${4:-{}}"
  jq -e 'type == "object" and length == 0' <<< "$variables"
}
bad a b c '{}'
EOF
  assert_failure
}
