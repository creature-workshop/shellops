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

@test "linear links: the panel groups the issues the merge closes apart from the ones it mentions, each a titled link saying where and how" {
  run with_links '
issue="$(@obj \
  ".identifier" "OPS-51" \
  ".url" "https://linear.app/example/issue/OPS-51" \
  ".title" "Auto-close on merge")"
records="$(@arr \
  "$(@obj ".id" "OPS-51" ".where" "description" ".how" "clause")" \
  "$(@obj ".id" "OPS-84" ".where" "branch" ".how" "mention")" \
  "$(@obj ".id" "OPS-84" ".where" "thread" ".how" "mention")")"
issues="$(@push "$(@arr)" "$issue")"

linear__reference_panel "$records" "$issues"
'
  assert_success
  assert_line --index 0 "**Linear issues referenced**"
  assert_line --index 1 ""
  assert_line --index 2 "Closes on merge:"
  assert_line --index 3 "- [OPS-51](https://linear.app/example/issue/OPS-51) — Auto-close on merge (a closing clause in the description)"
  assert_line --index 4 ""
  assert_line --index 5 "Mentioned:"
  assert_line --index 6 "- [OPS-84](https://linear.app/example/issue/OPS-84) (named in the branch name; named in a thread on the diff)"
}

@test "linear links: a heading with nothing under it is left out, and a reply of identifiers in a comment closes" {
  run with_links '
records="$(@arr \
  "$(@obj ".id" "OPS-51" ".where" "comment" ".how" "reply")" \
  "$(@obj ".id" "OPS-13" ".where" "commit" ".how" "list")")"
issue="$(@obj ".identifier" "OPS-51" ".url" "https://linear.app/example/issue/OPS-51")"

linear__reference_panel "$records" "$(@push "$(@arr)" "$issue")"
'
  assert_success
  assert_line "Closes on merge:"
  assert_line "- [OPS-13](https://linear.app/example/issue/OPS-13) (a Closes list in a commit message)"
  assert_line "- [OPS-51](https://linear.app/example/issue/OPS-51) (a reply of identifiers in a comment)"
  refute_output --partial "Mentioned:"
}

@test "linear links: the panel leaves identifiers bare when nothing resolved" {
  run with_links '
records="$(@arr "$(@obj ".id" "OPS-51" ".where" "title" ".how" "mention")")"

linear__reference_panel "$records" "$(@arr)"
'
  assert_success
  assert_line "- OPS-51 (named in the title)"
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
