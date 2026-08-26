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

# Imports the facade with SHELLOPS_FORGE=$1 and prints the method + URL of every
# request $2 makes, against a stubbed transport.
dispatch_log() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE="$1" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{}'
$2

http_mock_request_log
EOF
}

# Shared owner/repo/token plus the ids each writer addresses. Built with @obj
# so a case that needs a different field @set's it rather than reserializing.
gitlab_comment_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.pr_number' '7' \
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
    '.pr_number' '7' \
    '.body' 'd' \
    '.token' 'x'
}

forgejo_review_opts() {
  @obj \
    '.owner' 'a' \
    '.repo' 'b' \
    '.pr_number' '42' \
    '.body' 'd' \
    '.token' 'x'
}

# Prints "complete" when every forge_* dispatcher has a gitlab_* and forgejo_*
# implementation. A dispatcher is one line forwarding to the backend; matching
# that shape keeps the facade's own helpers out of the list.
dispatch_surface() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
source "$SHELLOPS_DIR/.envrc"

dispatchers() {
  grep -oE '^forge_[a-z_]+\(\)[[:space:]]*\{[[:space:]]*"\$\{__forge_api__BACKEND\}_[a-z_]+"' \
    "$SHELLOPS_DIR/lib/forge/api.sh" \
    | sed 's/^forge_//; s/().*//'
}

ops="$(dispatchers)"
[ -n "$ops" ] || { echo "no dispatchers matched -- has the facade's shape changed?"; exit 1; }

missing=""
for backend in gitlab forgejo; do
  for op in $ops; do
    grep -qE "^${backend}_${op}\(\)" "$SHELLOPS_DIR/lib/${backend}/api.sh" \
      || missing="$missing ${backend}_${op}"
  done
done

[ -z "$missing" ] || { echo "missing:$missing"; exit 1; }
echo "complete"
EOF
}

# ======================================================================
# forge_comment_is_reply
# ======================================================================

@test "forge_comment_is_reply (gitlab): a note in a thread is a reply" {
  run on_forge gitlab "forge_comment_is_reply '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "true"
}

@test "forge_comment_is_reply (gitlab): a standalone note is not" {
  run on_forge gitlab "forge_comment_is_reply '{\"type\":null,\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "false"
}

@test "forge_comment_is_reply (gitlab): a quotation is just a quotation" {
  # The thread carries the relationship here, so quoting means nothing extra --
  # the mirror image of Forgejo, where it is the only evidence there is.
  run on_forge gitlab "forge_comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "false"
}

@test "forge_comment_is_reply (forgejo): a quoted parent reads as a reply" {
  run on_forge forgejo "forge_comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "true"
}

@test "forge_comment_is_reply (forgejo): an unquoted comment is not a reply" {
  run on_forge forgejo "forge_comment_is_reply '$(comment 'ABC-1')'"

  assert_success
  assert_output "false"
}

# ======================================================================
# forge_pushed_range
#
# Each backend reads its own runner's variables, so a case sets one pair and
# clears the other: a GitLab pipeline seeing GITHUB_SHA would be reading another
# forge's environment.
# ======================================================================

@test "forge_pushed_range (gitlab): both ends come from the CI variables" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge_pushed_range (gitlab): outside CI the range ends at HEAD" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123
    unset CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..HEAD"
}

@test "forge_pushed_range (gitlab): a first push has no baseline" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
    export CI_COMMIT_SHA=def456
    forge_pushed_range'

  assert_success
  assert_output ""
}

@test "forge_pushed_range (gitlab): no variables at all is no baseline" {
  run on_forge gitlab '
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output ""
}

@test "forge_pushed_range (forgejo): both ends come from the Actions variables" {
  run on_forge forgejo '
    export GITHUB_EVENT_BEFORE=abc123 GITHUB_SHA=def456
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge_pushed_range (forgejo): the other forge's variables are not read" {
  run on_forge forgejo '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge_pushed_range'

  assert_success
  assert_output ""
}

# ======================================================================
# forge_comment_authored_body
# ======================================================================

@test "forge_comment_authored_body (forgejo): the quoted parent is not the author's" {
  run on_forge forgejo "forge_comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (forgejo): an unquoted comment is entirely the author's" {
  run on_forge forgejo "forge_comment_authored_body '$(comment 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): an unquoted reply is entirely the author's" {
  run on_forge gitlab "forge_comment_authored_body '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): a threaded reply that also quotes drops the quotation" {
  # Threading makes the quotation redundant here, but people write it anyway.
  # What a quotation means does not change with the backend; only the evidence
  # that this is a reply at all does.
  run on_forge gitlab \
    "forge_comment_authored_body '$(jq -cn --arg b '> which issues?

ABC-1' '{type: "DiscussionNote", body: $b}')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): a quotation outside a thread is left alone" {
  run on_forge gitlab "forge_comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "$(printf '%s\n' '> which issues?' '' 'ABC-1')"
}

@test "forge_comment_authored_body: a body-less comment is empty rather than an error" {
  run on_forge gitlab "forge_comment_authored_body '{}'"

  assert_success
  assert_output ""
}

# ======================================================================
# forge_code_review_comments / forge_code_review_description
# ======================================================================

@test "forge_code_review_comments: an unreachable review yields no comments" {
  # A commit can name a review that has since been deleted. That is a gap in
  # what we can read, not a reason to fail the run.
  run on_forge gitlab "forge_code_review_comments \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output "[]"
}

@test "forge_code_review_description: an unreachable review yields no text" {
  run on_forge gitlab "forge_code_review_description \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output ""
}

# ======================================================================
# The writers, and the dispatch surface as a whole
# ======================================================================

@test "forge_update_pr_comment: dispatches to the gitlab backend" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{"data":{"updateNote":{"note":{"id":"gid://gitlab/Note/4070","body":"new"},"errors":[]}}}'
forge_update_pr_comment '$(gitlab_comment_opts)' 'new' >/dev/null

http_mock_request_log
EOF

  assert_success
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "forge_update_pr_comment: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge_update_pr_comment '$(forgejo_comment_opts)' 'new' >/dev/null"

  assert_success
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forge_delete_pr_comment: dispatches to the gitlab backend" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
source "\$SHELLOPS_DIR/lib/http/api.sh"
source "\$TEST_DIR/helpers/http_mock.bash"
http_mock_reset

http_mock_enqueue '{"data":{"destroyNote":{"note":{"id":"gid://gitlab/Note/4070"},"errors":[]}}}'
forge_delete_pr_comment '$(gitlab_comment_opts)' >/dev/null

http_mock_request_log
EOF

  assert_success
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "forge_delete_pr_comment: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge_delete_pr_comment '$(forgejo_comment_opts)' >/dev/null"

  assert_success
  assert_output --partial "DELETE"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forge_update_pull_request: dispatches to the gitlab backend" {
  run dispatch_log gitlab \
    "forge_update_pull_request '$(gitlab_review_opts)' >/dev/null"

  assert_success
  assert_output --partial "PUT"
  assert_output --partial "/merge_requests/7"
}

@test "forge_update_pull_request: dispatches to the forgejo backend" {
  run dispatch_log forgejo \
    "forge_update_pull_request '$(forgejo_review_opts)' >/dev/null"

  assert_success
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/pulls/42"
}

@test "forge facade: every dispatcher has an implementation on both backends" {
  run dispatch_surface

  assert_success
  assert_output "complete"
}

# ==========================================================================
# Hand-back composites
# ==========================================================================

@test "forge_mention: a username becomes a mention on either forge" {
  run on_forge gitlab 'forge_mention jerrod'
  assert_success
  assert_output "@jerrod"

  run on_forge forgejo 'forge_mention jerrod'
  assert_success
  assert_output "@jerrod"
}

@test "forge_hand_back_reviews: every waiting reviewer gets the review back" {
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  run on_forge gitlab '
gitlab_reviews_awaiting_author() {
  printf "%s\n" "[{\"iid\":\"128\",\"url\":\"u\",\"branch\":\"feat/x\",\"draft\":false,\"reviewers\":[\"jerrod\",\"blizz\"]}]"
}
gitlab_request_review() {
  printf "requested %s from %s\n" "$(@get "$1" ".pr_number")" "$(@get "$1" ".reviewer")" >&2
  printf "{}\n"
}
forge_hand_back_reviews "{\"token\":\"x\"}"
'
  assert_success
  assert_output --partial "requested 128 from jerrod"
  assert_output --partial "requested 128 from blizz"
  assert_output --partial '"iid":"128"'
}

@test "forge_hand_back_reviews: nothing waiting acts on nobody and prints an empty answer" {
  run on_forge gitlab '
gitlab_reviews_awaiting_author() { printf "[]\n"; }
gitlab_request_review() { printf "should not run\n" >&2; return 1; }
forge_hand_back_reviews "{\"token\":\"x\"}"
'
  assert_success
  refute_output --partial "should not run"
}

# ==========================================================================
# Token resolution
# ==========================================================================

# Imports the facade with SHELLOPS_FORGE=$1, every token variable cleared and
# only the VAR=VAL pairs in $3.. set, then runs $2 against it.
with_tokens() {
  with_tokens__forge="$1"
  with_tokens__run="$2"
  shift 2

  env -u GITLAB_TOKEN -u FORGEJO_TOKEN -u FORGE_PR_TOKEN -u FORGE_ADMIN_TOKEN \
    SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE="$with_tokens__forge" "$@" \
    bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
$with_tokens__run
EOF
}

@test "forge_resolve_token: the bot token wins over the admin token" {
  run with_tokens gitlab 'forge_resolve_token' FORGE_PR_TOKEN=bot FORGE_ADMIN_TOKEN=admin
  assert_success
  assert_output "bot"
}

@test "forge_resolve_token: the admin token is the last resort" {
  run with_tokens gitlab 'forge_resolve_token' FORGE_ADMIN_TOKEN=admin
  assert_success
  assert_output "admin"
}

@test "forge_resolve_token: a missing forge token is not an error" {
  run with_tokens gitlab 'forge_resolve_token'
  assert_success
  assert_output ""
}

@test "forge_require_token: a token is printed like forge_resolve_token" {
  run with_tokens gitlab 'forge_require_token' FORGE_PR_TOKEN=bot
  assert_success
  assert_output "bot"
}

@test "forge_require_token: a missing forge token names what would supply one" {
  run with_tokens gitlab 'forge_require_token'
  assert_failure
  assert_output --partial "FORGE_PR_TOKEN"
  assert_output --partial "FORGE_ADMIN_TOKEN"
}
