#!/usr/bin/env bats
# Covers the forge facade: what it reads out of a comment, what it reports about
# the range a run was triggered for, and that every dispatcher reaches a real
# implementation on both backends.
#
# The backends answer the reply question from different evidence -- GitLab from
# the thread a note belongs to, Forgejo from the convention of quoting what you
# are answering -- so almost every reading case below is asserted against both.
#
# The facade resolves its backend once at import time from SHELLOPS_FORGE, so
# each case imports it in a child shell with that variable already set.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
}

# Imports the facade with SHELLOPS_FORGE=$1 and runs $2 against it.
on_forge() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE="$1" bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
$2
EOF
}

# A comment whose body is the given lines, as the backends hand it to us.
comment() {
  jq -cn --arg body "$(printf '%s\n' "$@")" '{body: $body}'
}

# Imports the facade with SHELLOPS_FORGE=$1, loads that adaptor ahead of the
# stubbed transport (loading brings the real one with it), and prints the
# method + URL of every request $2 makes.
dispatch_log() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE="$1" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__load_adaptor "\$(forge__selected)"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{}'
$2

http_mock_request_log
EOF
}

# Imports the facade with SHELLOPS_FORGE=$1, loads that adaptor ahead of the
# stubbed transport, queues one failed request so the host is unreachable
# without the network, and runs $2 against it.
on_unreachable_forge() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE="$1" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__load_adaptor "\$(forge__selected)"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue_fail
$2
EOF
}

# Shared owner/repo/token plus the ids each writer addresses. Built with @obj
# so a case that needs a different field @set's it rather than reserializing.
gitlab_comment_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.review_number' '7' \
    '.comment_id' 'gid://gitlab/Note/4070' \
    '.token' 'x'
}

forgejo_comment_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.comment_id' '4070' \
    '.token' 'x'
}

gitlab_review_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.review_number' '7' \
    '.body' 'd' \
    '.token' 'x'
}

forgejo_review_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.review_number' '42' \
    '.body' 'd' \
    '.token' 'x'
}

# Prints "complete" when every forge_* dispatcher has a gitlab_*, forgejo_* and
# github_* implementation once those adaptors are loaded. A dispatcher is one line
# handing its op to the registry; matching that shape keeps the facade's own
# helpers out of the list.
dispatch_surface() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"
import "$SHELLOPS_DIR/lib/forge/api.sh"

dispatchers() {
  grep -oE '^forge__[a-z_]+\(\)[[:space:]]*\{[[:space:]]*__forge__dispatch [a-z_]+' \
    "$SHELLOPS_DIR/lib/forge/api.sh" \
    | sed 's/^forge__//; s/().*//'
}

ops="$(dispatchers)"
[ -n "$ops" ] || { echo "no dispatchers matched -- has the facade's shape changed?"; exit 1; }

missing=""
for backend in gitlab forgejo github; do
  forge__load_adaptor "$backend"
  for op in $ops; do
    command -v "${backend}_${op}" >/dev/null 2>&1 \
      || missing="$missing ${backend}_${op}"
  done
done

[ -z "$missing" ] || { echo "missing:$missing"; exit 1; }
echo "complete"
EOF
}

@test "forge__comment_is_reply (gitlab): a note in a thread is a reply" {
  run on_forge gitlab "forge__comment_is_reply '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "true"
}

@test "forge__comment_is_reply (gitlab): a standalone note is not" {
  run on_forge gitlab "forge__comment_is_reply '{\"type\":null,\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "false"
}

@test "forge__comment_is_reply (gitlab): a quotation is just a quotation" {
  # The thread carries the relationship here, so quoting means nothing extra --
  # the mirror image of Forgejo, where it is the only evidence there is.
  run on_forge gitlab "forge__comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "false"
}

@test "forge__comment_is_reply (forgejo): a quoted parent reads as a reply" {
  run on_forge forgejo "forge__comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "true"
}

@test "forge__comment_is_reply (forgejo): an unquoted comment is not a reply" {
  run on_forge forgejo "forge__comment_is_reply '$(comment 'ABC-1')'"

  assert_success
  assert_output "false"
}

# Each backend reads its own runner's variables, so every pushed_range case
# sets one pair and clears the other: a GitLab pipeline seeing GITHUB_SHA
# would be reading another forge's environment.
@test "forge__pushed_range (gitlab): both ends come from the CI variables" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge__pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge__pushed_range (gitlab): outside CI the range ends at HEAD" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123
    unset CI_COMMIT_SHA
    forge__pushed_range'

  assert_success
  assert_output "abc123..HEAD"
}

@test "forge__pushed_range (gitlab): a first push has no baseline" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
    export CI_COMMIT_SHA=def456
    forge__pushed_range'

  assert_success
  assert_output ""
}

@test "forge__pushed_range (gitlab): no variables at all is no baseline" {
  run on_forge gitlab '
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge__pushed_range'

  assert_success
  assert_output ""
}

@test "forge__pushed_range (forgejo): both ends come from the Actions variables" {
  run on_forge forgejo '
    export GITHUB_EVENT_BEFORE=abc123 GITHUB_SHA=def456
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge__pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge__pushed_range (forgejo): the other forge's variables are not read" {
  run on_forge forgejo '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge__pushed_range'

  assert_success
  assert_output ""
}

@test "forge__comment_authored_body (forgejo): the quoted parent is not the author's" {
  run on_forge forgejo "forge__comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge__comment_authored_body (forgejo): an unquoted comment is entirely the author's" {
  run on_forge forgejo "forge__comment_authored_body '$(comment 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge__comment_authored_body (gitlab): an unquoted reply is entirely the author's" {
  run on_forge gitlab "forge__comment_authored_body '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "ABC-1"
}

@test "forge__comment_authored_body (gitlab): a threaded reply that also quotes drops the quotation" {
  # Threading makes the quotation redundant here, but people write it anyway.
  # What a quotation means does not change with the backend; only the evidence
  # that this is a reply at all does.
  run on_forge gitlab \
    "forge__comment_authored_body '$(jq -cn --arg b '> which issues?

ABC-1' '{type: "DiscussionNote", body: $b}')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge__comment_authored_body (gitlab): a reply on the diff that quotes the line's thread drops the quotation" {
  # Threads on the diff are replies by construction, so the quotation is what
  # the replier answered, not what they wrote.
  run on_forge gitlab \
    "forge__comment_authored_body '$(jq -cn --arg b '> OPS-412

Agreed, and OPS-415 is the wider one.' '{type: "DiffNote", body: $b}')'"

  assert_success
  assert_output "Agreed, and OPS-415 is the wider one."
}

@test "forge__comment_authored_body (gitlab): a quotation outside a thread is left alone" {
  run on_forge gitlab "forge__comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "$(printf '%s\n' '> which issues?' '' 'ABC-1')"
}

@test "forge__comment_authored_body: a body-less comment is empty rather than an error" {
  run on_forge gitlab "forge__comment_authored_body '{}'"

  assert_success
  assert_output ""
}

@test "forge__code_review_comments: an unreachable review yields no comments" {
  # A commit can name a review that has since been deleted. That is a gap in
  # what we can read, not a reason to fail the run.
  run on_unreachable_forge gitlab "forge__code_review_comments \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output "[]"
}

@test "forge__review_url: the review's page under whichever key the backend spells it" {
  run on_forge gitlab "forge__review_url '{\"webUrl\":\"https://gl/-/merge_requests/7\"}'"
  assert_success
  assert_output "https://gl/-/merge_requests/7"

  run on_forge forgejo "forge__review_url '{\"html_url\":\"https://fj/pulls/7\"}'"
  assert_success
  assert_output "https://fj/pulls/7"

  run on_forge gitlab "forge__review_url '{\"iid\":7}'"
  assert_success
  assert_output ""
}

@test "forge__code_review_description: an unreachable review yields no text" {
  run on_unreachable_forge gitlab "forge__code_review_description \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output ""
}

@test "forge__update_review_comment: dispatches to the gitlab backend" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__load_adaptor "\$(forge__selected)"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{"data":{"updateNote":{"note":{"id":"gid://gitlab/Note/4070","body":"new"},"errors":[]}}}'
forge__update_review_comment '$(gitlab_comment_opts)' 'new' >/dev/null

http_mock_request_log
EOF

  assert_success
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "forge__update_review_comment: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge__update_review_comment '$(forgejo_comment_opts)' 'new' >/dev/null"

  assert_success
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forge__delete_review_comment: dispatches to the gitlab backend" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__load_adaptor "\$(forge__selected)"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{"data":{"destroyNote":{"note":{"id":"gid://gitlab/Note/4070"},"errors":[]}}}'
forge__delete_review_comment '$(gitlab_comment_opts)' >/dev/null

http_mock_request_log
EOF

  assert_success
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "forge__delete_review_comment: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge__delete_review_comment '$(forgejo_comment_opts)' >/dev/null"

  assert_success
  assert_output --partial "DELETE"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forge__update_review: dispatches to the gitlab backend" {
  run dispatch_log gitlab \
    "forge__update_review '$(gitlab_review_opts)' >/dev/null"

  assert_success
  assert_output --partial "PUT"
  assert_output --partial "/merge_requests/7"
}

@test "forge__update_review: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge__update_review '$(forgejo_review_opts)' >/dev/null"

  assert_success
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/pulls/42"
}

@test "forge facade: every dispatcher has an implementation on every backend" {
  run dispatch_surface

  assert_success
  assert_output "complete"
}

@test "forge__mention: a username becomes a mention on either forge" {
  run on_forge gitlab 'forge__mention jerrod'
  assert_success
  assert_output "@jerrod"

  run on_forge forgejo 'forge__mention jerrod'
  assert_success
  assert_output "@jerrod"
}

@test "forge__hand_back_reviews: every waiting reviewer gets the review back" {
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge gitlab '
gitlab_reviews_awaiting_author() {
  printf "%s\n" "[{\"iid\":\"128\",\"url\":\"u\",\"branch\":\"feat/x\",\"draft\":false,\"reviewers\":[\"jerrod\",\"blizz\"]}]"
}
gitlab_request_review() {
  printf "requested %s from %s\n" "$(@get "$1" ".review_number")" "$(@get "$1" ".reviewer")" >&2
  printf "{}\n"
}
forge__hand_back_reviews "{\"token\":\"x\"}"
'
  assert_success
  assert_output --partial "requested 128 from jerrod"
  assert_output --partial "requested 128 from blizz"
  assert_output --partial '"iid":"128"'
}

@test "forge__hand_back_reviews: nothing waiting acts on nobody and prints an empty answer" {
  run on_forge gitlab '
gitlab_reviews_awaiting_author() { printf "[]\n"; }
gitlab_request_review() { printf "should not run\n" >&2; return 1; }
forge__hand_back_reviews "{\"token\":\"x\"}"
'
  assert_success
  refute_output --partial "should not run"
}

# Imports the facade with SHELLOPS_FORGE=$1, every token variable cleared and
# only the VAR=VAL pairs in $3.. set, then runs $2 against it.
with_tokens() {
  with_tokens__forge="$1"
  with_tokens__run="$2"
  shift 2

  env -u GITLAB_TOKEN -u FORGEJO_TOKEN -u GITHUB_TOKEN -u FORGE_PR_TOKEN -u FORGE_ADMIN_TOKEN \
    SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE="$with_tokens__forge" "$@" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
$with_tokens__run
EOF
}

@test "forge__resolve_token: the bot token wins over the admin token" {
  run with_tokens gitlab 'forge__resolve_token' FORGE_PR_TOKEN=bot FORGE_ADMIN_TOKEN=admin
  assert_success
  assert_output "bot"
}

@test "forge__resolve_token: the admin token is the last resort" {
  run with_tokens gitlab 'forge__resolve_token' FORGE_ADMIN_TOKEN=admin
  assert_success
  assert_output "admin"
}

@test "forge__resolve_token: a missing forge token is not an error" {
  run with_tokens gitlab 'forge__resolve_token'
  assert_success
  assert_output ""
}

@test "forge__require_token: a token is printed like forge__resolve_token" {
  run with_tokens gitlab 'forge__require_token' FORGE_PR_TOKEN=bot
  assert_success
  assert_output "bot"
}

@test "forge__require_token: a missing forge token names what would supply one" {
  run with_tokens gitlab 'forge__require_token'
  assert_failure
  assert_output --partial "FORGE_PR_TOKEN"
  assert_output --partial "FORGE_ADMIN_TOKEN"
}

@test "forge__token_env_for: the forge the run is on answers to the stable name" {
  run with_tokens gitlab 'forge__token_env_for gitlab'
  assert_success
  assert_output "FORGE_ADMIN_TOKEN"
}

@test "forge__token_env_for: github answers to GITHUB_TOKEN even where the run is" {
  run with_tokens gitlab 'forge__token_env_for github'
  assert_success
  assert_output "GITHUB_TOKEN"
}

@test "forge__token_env_for: another forge asked by name answers to its own name" {
  run with_tokens gitlab 'forge__token_env_for forgejo'
  assert_success
  assert_output "FORGEJO_TOKEN"
}

@test "forge__token_env_for: the name comes from the adaptor, not from the facade" {
  # shellcheck disable=SC2016  # the body is a program for the child shell
  run with_tokens gitlab '
github_token_env() { printf "ASKED_THE_ADAPTOR\n"; }
forge__token_env_for github
'
  assert_success
  assert_output "ASKED_THE_ADAPTOR"
}

@test "forge__token_for: the variable the forge answers to supplies the token" {
  run with_tokens gitlab 'forge__token_for github ""' GITHUB_TOKEN=gh
  assert_success
  assert_output "gh"
}

@test "forge__token_for: the variable named in the call wins" {
  run with_tokens gitlab 'forge__token_for github OTHER_TOKEN' GITHUB_TOKEN=gh OTHER_TOKEN=other
  assert_success
  assert_output "other"
}

@test "forge__token_for: an unset variable is a note and no token" {
  run with_tokens gitlab 'forge__token_for github ""'
  assert_success
  assert_output --partial "GITHUB_TOKEN is unset; asking github unauthenticated"
}

@test "forge__review_in_context: the number the environment carries wins" {
  run on_forge gitlab 'CI_COMMIT_PULL_REQUEST=42 forge__review_in_context'
  assert_success
  assert_output "42"
}

@test "forge__comment_token: the review bot's token, else the admin token, else nothing" {
  run on_forge gitlab 'FORGE_PR_TOKEN=bot FORGE_ADMIN_TOKEN=admin forge__comment_token; FORGE_PR_TOKEN= FORGE_ADMIN_TOKEN=admin forge__comment_token; FORGE_PR_TOKEN= FORGE_ADMIN_TOKEN= forge__comment_token'
  assert_success
  assert_line --index 0 "bot"
  assert_line --index 1 "admin"
  assert_equal "${#lines[@]}" 2
}

@test "forge__review_ref: spells a review the way each forge writes it" {
  run on_forge gitlab 'forge__review_ref 12'
  assert_output "!12"

  run on_forge forgejo 'forge__review_ref 12'
  assert_output "#12"
}

@test "forge__review_from_url (gitlab): the merge request a page points at, its group path nested or not, and nothing for another page or host" {
  run on_forge gitlab '
export GITLAB_API_BASE=https://gl.example
forge__review_from_url https://gl.example/org/sub/tool/-/merge_requests/7#note_1 | jq -c .
forge__review_from_url "https://gl.example/org/tool/-/merge_requests/8/diffs?x=1" | jq -c .
forge__review_from_url https://gl.example/org/tool/-/jobs/9
forge__review_from_url https://gl.example/org/tool/-/merge_requests/new
forge__review_from_url https://elsewhere.example/org/tool/-/merge_requests/7
println end
'
  assert_success
  assert_line --index 0 '{"owner":"org/sub","repo":"tool","review_number":7}'
  assert_line --index 1 '{"owner":"org","repo":"tool","review_number":8}'
  assert_line --index 2 "end"
}

@test "forge__review_from_url (forgejo): the pull request a page points at, and nothing for another page or host" {
  run on_forge forgejo '
export FORGEJO_API_BASE=https://fj.example
forge__review_from_url https://fj.example/org/tool/pulls/7#issuecomment-1 | jq -c .
forge__review_from_url https://fj.example/org/tool/pulls/8/files | jq -c .
forge__review_from_url https://fj.example/org/tool/issues/9
forge__review_from_url https://fj.example/org/tool/pulls
forge__review_from_url https://elsewhere.example/org/tool/pulls/7
println end
'
  assert_success
  assert_line --index 0 '{"owner":"org","repo":"tool","review_number":7}'
  assert_line --index 1 '{"owner":"org","repo":"tool","review_number":8}'
  assert_line --index 2 "end"
}

@test "forge__review_from_url (github): the pull request a page points at, under github.com rather than the API" {
  run on_forge gitlab '
forge__review_from_url "{\"forge\":\"github\"}" >/dev/null 2>&1 || true
github_review_from_url https://github.com/org/tool/pull/7#issuecomment-1 | jq -c .
github_review_from_url https://github.com/org/tool/issues/9
github_review_from_url https://api.github.com/repos/org/tool/pulls/7
println end
'
  assert_success
  assert_line --index 0 '{"owner":"org","repo":"tool","review_number":7}'
  assert_line --index 1 "end"
}

@test "forge__review_page: the page of a code review on each forge, and the inverse of forge__review_from_url" {
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge gitlab '
export GITLAB_API_BASE=https://gl.example
forge__review_page "{\"owner\":\"org/sub\",\"repo\":\"tool\",\"review_number\":7}"
page="$(forge__review_page "{\"owner\":\"org\",\"repo\":\"tool\",\"review_number\":8}")"
forge__review_from_url "$page" | jq -c .
forge__review_page "{\"owner\":\"org\",\"repo\":\"tool\"}" 2>/dev/null || println refused
'
  assert_success
  assert_line --index 0 "https://gl.example/org/sub/tool/-/merge_requests/7"
  assert_line --index 1 '{"owner":"org","repo":"tool","review_number":8}'
  assert_line --index 2 "refused"

  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge forgejo '
export FORGEJO_API_BASE=https://fj.example
forge__review_page "{\"owner\":\"org\",\"repo\":\"tool\",\"review_number\":7}"
page="$(forge__review_page "{\"owner\":\"org\",\"repo\":\"tool\",\"review_number\":8}")"
forge__review_from_url "$page" | jq -c .
'
  assert_success
  assert_line --index 0 "https://fj.example/org/tool/pulls/7"
  assert_line --index 1 '{"owner":"org","repo":"tool","review_number":8}'

  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge gitlab '
forge__load_adaptor github
github_review_page "{\"owner\":\"org\",\"repo\":\"tool\",\"review_number\":7}"
page="$(github_review_page "{\"owner\":\"org\",\"repo\":\"tool\",\"review_number\":8}")"
github_review_from_url "$page" | jq -c .
'
  assert_success
  assert_line --index 0 "https://github.com/org/tool/pull/7"
  assert_line --index 1 '{"owner":"org","repo":"tool","review_number":8}'
}

@test "forge__review_state: open, merged or closed under whichever keys the backend spells it, and nothing without a state" {
  run on_forge gitlab '
forge__review_state "{\"state\":\"opened\"}"
forge__review_state "{\"state\":\"locked\"}"
forge__review_state "{\"state\":\"merged\"}"
forge__review_state "{\"state\":\"closed\"}"
forge__review_state "{\"state\":\"open\"}"
forge__review_state "{\"state\":\"closed\",\"merged\":true}"
forge__review_state "{\"state\":\"closed\",\"merged\":false}"
forge__review_state "{\"iid\":7}"
println end
'
  assert_success
  assert_line --index 0 "open"
  assert_line --index 1 "open"
  assert_line --index 2 "merged"
  assert_line --index 3 "closed"
  assert_line --index 4 "open"
  assert_line --index 5 "merged"
  assert_line --index 6 "closed"
  assert_line --index 7 "end"
}

@test "forge__no_run_push_options: GitLab is asked with ci.skip, Forgejo has no option to ask" {
  run on_forge gitlab 'forge__no_run_push_options'
  assert_success
  assert_output "$(@arr ci.skip)"

  run on_forge forgejo 'forge__no_run_push_options'
  assert_success
  assert_output "$(@arr)"
}
