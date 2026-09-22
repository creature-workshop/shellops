#!/usr/bin/env bats
# Each case runs its script in a child shell, so the expressions inside the
# single-quoted bodies are meant to stay unexpanded here.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

with_links() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/linear/links.sh"

$1
EOF
}

@test "linear links: the panel lists a resolved issue as a titled link" {
  run with_links '
issue="$(@obj \
  ".identifier" "OPS-51" \
  ".url" "https://linear.app/example/issue/OPS-51" \
  ".title" "Auto-close on merge")"
ids="$(@split "OPS-51")"
issues="$(@push "$(@arr)" "$issue")"

linear__reference_panel "$ids" "$issues"
'
  assert_success
  assert_output --partial "**Linear issues referenced**"
  assert_output --partial "- [OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge"
}

@test "linear links: the panel links an identifier no fetch answered for" {
  run with_links '
issue="$(@obj \
  ".identifier" "OPS-51" \
  ".url" "https://linear.app/example/issue/OPS-51" \
  ".title" "Auto-close on merge")"
ids="$(@split "OPS-51
OPS-84")"
issues="$(@push "$(@arr)" "$issue")"

linear__reference_panel "$ids" "$issues"
'
  assert_success
  assert_output --partial "- [OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge"
  assert_output --partial "- [OPS-84](https://linear.app/example/issue/OPS-84)"
}

@test "linear links: the panel leaves identifiers bare when nothing resolved" {
  run with_links '
ids="$(@split "OPS-51")"

linear__reference_panel "$ids" "$(@arr)"
'
  assert_success
  assert_output --partial "- OPS-51"
  refute_output --partial "]("
}

@test "linear links: an issue link carries its title" {
  run with_links '
issue="$(@obj \
  ".identifier" "OPS-51" \
  ".url" "https://linear.app/example/issue/OPS-51" \
  ".title" "Auto-close on merge")"

linear__issue_link "OPS-51" "$issue" ""
'
  assert_success
  assert_output "[OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge"
}

@test "linear links: an unresolved identifier links under the prefix" {
  run with_links 'linear__issue_link "OPS-51" "" "https://linear.app/example/issue"'
  assert_success
  assert_output "[OPS-51](https://linear.app/example/issue/OPS-51)"
}

@test "linear links: an unresolved identifier with no prefix stays bare" {
  run with_links 'linear__issue_link "OPS-51" "" ""'
  assert_success
  assert_output "OPS-51"
}

@test "linear links: the url prefix comes from the first issue carrying one" {
  run with_links '
bare="$(@obj ".identifier" "OPS-84")"
issue="$(@obj \
  ".identifier" "OPS-51" \
  ".url" "https://linear.app/example/issue/OPS-51/auto-close-on-merge")"
issues="$(@push "$(@push "$(@arr)" "$issue")" "$bare")"

linear__issues_url_prefix "$issues"
'
  assert_success
  assert_output "https://linear.app/example/issue"
}

@test "linear links: no issues means no prefix" {
  run with_links 'linear__issues_url_prefix "$(@arr)"'
  assert_success
  assert_output ""
}
