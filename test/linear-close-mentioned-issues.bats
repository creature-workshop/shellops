#!/usr/bin/env bats
# SC2030/SC2031 are waived because sourcing the action pulls in .envrc, which
# assigns SHELLOPS_DIR. shellcheck reads that as a subshell clobbering the value
# the tests then read; bats gives each test its own process, so it does not.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
}

@test "linear__find_done_state: returns Done state ID for OPS team" {
  source "$SHELLOPS_DIR/lib/linear/api.sh"

  local teams_json
  teams_json='[{"id":"team-ops-id","name":"Operations","key":"OPS","states":{"nodes":[{"id":"state-backlog","name":"Backlog","type":"backlog"},{"id":"state-done","name":"Done","type":"completed"}]}}]'

  run linear__find_done_state "$teams_json" "OPS"
  assert_success
  assert_output "state-done"
}

@test "linear__find_done_state: returns empty for unknown team" {
  source "$SHELLOPS_DIR/lib/linear/api.sh"

  local teams_json='[{"id":"t1","name":"Ops","key":"OPS","states":{"nodes":[{"id":"s1","name":"Done","type":"completed"}]}}]'

  run linear__find_done_state "$teams_json" "NOPE"
  assert_success
  assert_output ""
}

@test "close-mentioned-issues: skips gracefully when LINEAR_API_KEY is unset" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export FORGE_ADMIN_TOKEN="test-token"
unset LINEAR_API_KEY
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
main
EOF
  assert_success
  assert_output --partial "LINEAR_API_KEY not set"
}

@test "close-mentioned-issues: skips gracefully when FORGE_ADMIN_TOKEN is unset" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-token"
unset FORGE_ADMIN_TOKEN
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
main
EOF
  assert_success
  assert_output --partial "FORGE_ADMIN_TOKEN not set"
}

@test "forge__code_review_refs (gitlab): reads the merge-request footer" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge__code_review_refs "See merge request creature-workshop/shellops!123"
EOF
  assert_success
  assert_output "123"
}

@test "forge__code_review_refs (forgejo): reads the (#N) suffix" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge__code_review_refs "feat: system package installer API (#39)"
EOF
  assert_success
  assert_output "39"
}

@test "close-mentioned-issues (gitlab): collect_review_numbers reads the merge-request footer" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
export GIT_REPO="$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q

git checkout -b feature -q
git commit --allow-empty -m "feat: body-only ref" -q
git checkout main -q
before="$(git rev-parse HEAD)"
git merge --no-ff feature \
  -m "Merge branch 'feature' into 'main'" \
  -m "feat: do the thing" \
  -m "See merge request creature-workshop/shellops!123" -q
after="$(git rev-parse HEAD)"

export CI_COMMIT_BEFORE_SHA="$before"
export CI_COMMIT_SHA="$after"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

collect_review_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_struct '["123"]'
}

@test "close-mentioned-issues (forgejo): collect_review_numbers reads (#N) merge subjects" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=forgejo bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
export GIT_REPO="$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q

git checkout -b feature -q
git commit --allow-empty -m "feat: something" -q
git checkout main -q
git merge --no-ff feature -m "Merge pull request #42 from feature (#42)" -q

unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
export GITHUB_SHA="$(git rev-parse HEAD)"
export GITHUB_EVENT_BEFORE="$(git rev-parse HEAD~1)"

collect_review_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_struct '["42"]'
}

@test "close-mentioned-issues: collect_review_numbers is empty when range has no references" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
export GIT_REPO="$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
before="$(git rev-parse HEAD)"
git commit --allow-empty -m "chore: nothing here" -q
after="$(git rev-parse HEAD)"

export CI_COMMIT_BEFORE_SHA="$before"
export CI_COMMIT_SHA="$after"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

collect_review_numbers
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_struct "[]"
}

@test "close-mentioned-issues: a declaration in a direct push commit closes, without a PR number" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE=gitlab bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

TMPGIT="$(mktemp -d)"
cd "$TMPGIT"
export GIT_REPO="$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
git commit --allow-empty -m "docs: mention issue" -m "Closes OPS-51 directly from a push." -q

export CI_COMMIT_BEFORE_SHA="$(git rev-parse HEAD~1)"
export CI_COMMIT_SHA="$(git rev-parse HEAD)"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

@obj forge_options '.token' 'test-gitlab'
@arr reviews
@arr no_threads
comments="$(review_comments "$reviews" "$forge_options")"
declaring="$(declaring_sources "$reviews" "$forge_options")"
sources="$(mention_sources "$declaring" "$comments" "$no_threads")"
@println "$(linear__closing_ids "$(linear__mention_records_in "$sources" "OPS")")"
rm -rf "$TMPGIT"
EOF
  assert_success
  assert_output "OPS-51"
}

@test "close-mentioned-issues (forgejo): the body declares, a comment's prose does not" {
  # SHELLOPS_FORGE is explicit because it defaults to gitlab: without it this
  # ran the GitLab backend over Forgejo fixtures, found nothing in the body, and
  # passed only on the bare OPS-51 in the comments.
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=forgejo \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
export FORGE_ADMIN_TOKEN="test-forgejo"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge__load_adaptor forgejo
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
# Comments are fetched before the description, and each comment is read as a
# source of its own.
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-comments.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/forgejo-pr-body.json"

# The description is the only declaration here, so the commits have to be a
# repo of this test's own making: an unpinned range falls back to the last ten
# commits of whatever repo the suite runs in, and any of them may say
# "closes OPS-something".
TMPGIT="\$(mktemp -d)"
cd "\$TMPGIT"
export GIT_REPO="\$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
export GITHUB_EVENT_BEFORE="\$(git rev-parse HEAD)"
git commit --allow-empty -m "chore: a push that declares nothing" -q
export GITHUB_SHA="\$(git rev-parse HEAD)"
unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA

@obj forge_options '.token' 'test-forgejo'
@arr reviews 42
comments="\$(review_comments "\$reviews" "\$forge_options")"
declaring="\$(declaring_sources "\$reviews" "\$forge_options")"
@arr no_threads
sources="\$(mention_sources "\$declaring" "\$comments" "\$no_threads")"
@println "\$(linear__closing_ids "\$(linear__mention_records_in "\$sources" "OPS")")"
rm -rf "\$TMPGIT"
EOF
  assert_success
  # The body implements OPS-51 and one comment answers with a bare "OPS-51".
  # The third comment says "also closes OPS-84" -- prose about a neighbouring
  # ticket, which used to close it.
  assert_output "OPS-51"
}

@test "close-mentioned-issues (gitlab): the MR body declares, a note's prose does not" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
export FORGE_ADMIN_TOKEN="test-gitlab"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
# forge__list_review_comments -> GraphQL POST (list-mr-notes query, one page).
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes.json"
# forge__get_review -> single GraphQL POST returning the MR.
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-body.json"

# As above: the commits are this test's own, so the description is the only
# thing declaring anything.
TMPGIT="\$(mktemp -d)"
cd "\$TMPGIT"
export GIT_REPO="\$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
export CI_COMMIT_BEFORE_SHA="\$(git rev-parse HEAD)"
git commit --allow-empty -m "chore: a push that declares nothing" -q
export CI_COMMIT_SHA="\$(git rev-parse HEAD)"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

@obj forge_options '.token' 'test-gitlab' '.owner' 'creature-workshop' '.repo' 'shellops'
@arr reviews 42
comments="\$(review_comments "\$reviews" "\$forge_options")"
declaring="\$(declaring_sources "\$reviews" "\$forge_options")"
@arr no_threads
sources="\$(mention_sources "\$declaring" "\$comments" "\$no_threads")"
@println "\$(linear__closing_ids "\$(linear__mention_records_in "\$sources" "OPS")")"

http_mock_request_log
rm -rf "\$TMPGIT"
EOF
  assert_success
  # OPS-51 is declared by the MR description and answered by a bare-reference
  # note. OPS-84 appears only inside a note's sentence, so it stays open.
  assert_output --partial "OPS-51"
  refute_output --partial "OPS-84"
  # MR notes are fetched via GraphQL, not the issue-comments endpoint.
  assert_output --partial "/api/graphql"
}

@test "close-mentioned-issues (gitlab): a thread on the diff is reported as mentioned and closes nothing" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" TEST_DIR="$TEST_DIR" SHELLOPS_FORGE=gitlab \
    bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export LINEAR_API_KEY="test-linear"
export FORGE_ADMIN_TOKEN="test-gitlab"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
forge__load_adaptor gitlab
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
# GitLab serves the conversation and the threads as one notes list, so the
# conversation read and the threads read each fetch it and keep their half.
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"
# forge__get_review -> single GraphQL POST returning the MR.
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-body.json"

# The commits are this test's own, so the description is the only thing
# declaring anything.
TMPGIT="\$(mktemp -d)"
cd "\$TMPGIT"
export GIT_REPO="\$TMPGIT"
git init -q -b main
git config user.email "test@test.local"
git config user.name "Test"
git commit --allow-empty -m "initial" -q
export CI_COMMIT_BEFORE_SHA="\$(git rev-parse HEAD)"
git commit --allow-empty -m "chore: a push that declares nothing" -q
export CI_COMMIT_SHA="\$(git rev-parse HEAD)"
unset GITHUB_EVENT_BEFORE GITHUB_SHA

@obj forge_options '.token' 'test-gitlab' '.owner' 'creature-workshop' '.repo' 'shellops'
@arr reviews 42
comments="\$(review_comments "\$reviews" "\$forge_options")"
threads="\$(review_thread_comments "\$reviews" "\$forge_options")"
declaring="\$(declaring_sources "\$reviews" "\$forge_options")"
sources="\$(mention_sources "\$declaring" "\$comments" "\$threads")"
records="\$(linear__mention_records_in "\$sources" "OPS")"
closing="\$(linear__closing_ids "\$records")"
mentioned="\$(linear__mentioned_ids "\$records")"
@join closing_list "\$closing" ","
println "\$closing_list"
@join mentioned_list "\$mentioned" ","
println "\$mentioned_list"
@difference unclaimed "\$mentioned" "\$closing"
report_unclaimed "\$unclaimed"
rm -rf "\$TMPGIT"
EOF
  assert_success
  # OPS-51 is declared by the description and answered by a bare note on the
  # conversation. The threads on the diff name OPS-412 bare on a line, OPS-413
  # in a sentence about a follow-up, and OPS-415 under a quoted OPS-412: every
  # one is a mention, and none of them closes.
  assert_line --index 0 "OPS-51"
  assert_line --index 1 "OPS-412,OPS-413,OPS-415,OPS-51"
  assert_line --index 2 "Mentioned without a closing keyword, left open: OPS-412, OPS-413, OPS-415"
}

@test "mention_sources: the declaring sources, then the conversation, then the threads, each text with its where" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

@arr texts 'Closes OPS-1'
declaring="$(linear__sources_at commit "$texts")"
comments='[{"body":"OPS-2"}]'
threads='[{"body":"Filed OPS-3 for this line."}]'
sources="$(mention_sources "$declaring" "$comments" "$threads")"
@pluck where "$sources" .where; @to_json __shown "$where"; println "$__shown"
@pluck text "$sources" .text; @to_json __shown "$text"; println "$__shown"
EOF
  assert_success
  assert_line --index 0 '["commit","comment","thread"]'
  assert_line --index 1 '["Closes OPS-1","OPS-2","Filed OPS-3 for this line."]'
}

# Prints the IDs declared closed by prose $1 and comment bodies $2 (a JSON array
# of strings, defaulting to none), as compact JSON: the union of the two
# declaration forms. The spellings themselves live in test/linear.api.bats,
# alongside the lib/linear functions that implement them; the cases here cover
# the action's own job -- combining a keyword declaration with a refs-only
# comment, and reporting what it left alone.
#
# The bodies are wrapped into comment objects here so that the cases below stay
# about the text. What shape a comment arrives in is the forge's business, and
# it is covered where that is the subject: test/forge.api.bats.
declared() {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
  @arr __declared__value "$1"
  declaring="$(linear__sources_at "$linear__refs__WHERE_DESCRIPTION" "$__declared__value")"
  @arr __declared__empty
  sources="$(mention_sources "$declaring" "$(as_comments "${2:-[]}")" "$__declared__empty")"
  json_of "$(linear__closing_ids "$(linear__mention_records_in "$sources" "OPS")")"
}

# Prints the struct array of texts $1 as comments: each text as the body of
# one.
as_comments() {
  @len __as_comments__count "$1"
  @arr __as_comments__out
  __as_comments__at=0
  while [ "$__as_comments__at" -lt "$__as_comments__count" ]; do
    @member __as_comments__body "$1" ".[$__as_comments__at]"
    @obj __as_comments__comment .body "$__as_comments__body"
    @push __as_comments__out "$__as_comments__out" "$__as_comments__comment"
    __as_comments__at=$((__as_comments__at + 1))
  done
  json_of "$__as_comments__out"
}

@test "closes on merge: a keyword in the prose closes" {
  run declared "Closes OPS-1"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "closes on merge: a bare mention in the prose closes nothing" {
  run declared "This is unrelated to OPS-319."

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a comment that is only a reference closes it" {
  # The sync-refs path: someone answers "which issues does this address?" with
  # a bare identifier, and that counts.
  run declared "no declarations here" '["OPS-320"]'

  assert_success
  assert_struct '["OPS-320"]'
}

@test "closes on merge: a comment with prose around a reference closes nothing" {
  run declared "no declarations here" '["we should revisit OPS-1 later"]'

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a comment needs no keyword, but prose still does" {
  # Same text in both places, opposite outcomes -- which is the whole point of
  # scoping the bare-reference rule to a comment that says nothing else.
  run declared "OPS-1" '["OPS-2"]'

  assert_success
  assert_struct '["OPS-2"]'
}

@test "closes on merge: both forms union, without duplicates" {
  run declared "Closes OPS-1" '["OPS-1","OPS-2"]'

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "closes on merge: one refs-only comment among several still counts" {
  run declared "" '["looks good to me","OPS-5","thanks!"]'

  assert_success
  assert_struct '["OPS-5"]'
}

@test "closes on merge: a keyword a comment writes into a sentence closes nothing" {
  # The bug this rule exists for: a reviewer describing a neighbouring ticket
  # transitioned it on merge. Same words in a commit or a description still do.
  run declared "" '["Nice — this also closes OPS-84 as a side effect."]'

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a keyword a comment quotes from the description closes nothing" {
  run declared "" '["> Closes OPS-84","","Did that land?"]'

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a comment that is nothing but a closing clause or list closes, as a bare reference does" {
  run declared "" '["Closes OPS-7.","Closes:\n- OPS-8\n- OPS-9"]'

  assert_success
  assert_struct '["OPS-7","OPS-8","OPS-9"]'
}

@test "conversation_sources: a comment is still read for mentions" {
  # Left out of the closures, not out of the log: report_unclaimed names what a
  # review brought up, and a comment is where most of that happens.
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

comments='[{"body":"Filed OPS-342 for the wider fix."}]'
sources="$(conversation_sources "$comments")"
@to_json __shown "$(linear__mentioned_ids "$(linear__mention_records_in "$sources" "OPS")")"; println "$__shown"
EOF
  assert_success
  assert_struct '["OPS-342"]'
}

# As declared(), but with a backend selected and comments given whole. The
# facade binds its backend when it is imported, so this needs its own shell.
declared_on() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE="$1" bash -euo pipefail <<EOF
export PROJ="\$SHELLOPS_DIR"
source "\$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
sources="\$(conversation_sources '$3')"
@to_json __shown "\$(linear__closing_ids "\$(linear__mention_records_in "\$sources" OPS)")"; println "\$__shown"
EOF
}

# A single comment whose body is the given lines.
one_comment() {
  @encode_string __one_comment__body "$(printf '%s\n' "$@")"
  @obj __one_comment__comment .body "$__one_comment__body"
  @arr __one_comment__out "$__one_comment__comment"
  json_of "$__one_comment__out"
}

@test "closes on merge (forgejo): a quote-reply with only a reference closes it" {
  # Answering sync-refs on Forgejo means quoting it, since there are no reply
  # threads to answer into. The quoted prompt is not the replier's words, so
  # what they actually said is the bare reference -- and that declares it.
  run declared_on forgejo "" \
    "$(one_comment '> **What Linear issue(s) does this PR address?**' '' 'OPS-320')"

  assert_success
  assert_struct '["OPS-320"]'
}

@test "closes on merge (forgejo): a quote-reply that says something else closes nothing" {
  run declared_on forgejo "" \
    "$(one_comment '> **What Linear issue(s) does this PR address?**' '' 'not sure, maybe OPS-320')"

  assert_success
  assert_struct "[]"
}

@test "closes on merge (gitlab): a threaded reply of one reference closes it" {
  run declared_on gitlab "" \
    '[{"type":"DiscussionNote","body":"OPS-320"}]'

  assert_success
  assert_struct '["OPS-320"]'
}

@test "closes on merge (gitlab): a quotation outside a thread is prose, not a reply" {
  # Nothing marks this as answering anything, so the quoted question counts as
  # text the author wrote -- which makes the comment prose rather than a bare
  # reference, and prose needs a keyword.
  run declared_on gitlab "" \
    "$(one_comment '> **What Linear issue(s) does this PR address?**' '' 'OPS-320')"

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a comment too long to have been written is not read" {
  # Six hundred lines of references is a paste, and a paste declares nothing.
  # The skip is announced on stderr, which `run` folds into the output here.
  # shellcheck disable=SC2046  # each reference is an argument of its own
  run declared_on gitlab "" \
    "$(one_comment $(seq 600 | sed 's/.*/OPS-9/'))"

  assert_success
  assert_line --index 0 "Skipping a comment of 600 lines; too long to be a declaration."
  assert_line --index 1 "[]"
}

@test "scannable: text under the limit passes through" {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

  run scannable "a line" "a comment"

  assert_success
  assert_output "a line"
}

@test "scannable: text over the limit is dropped, and says so" {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

  run bash -c "
    source '$SHELLOPS_DIR/actions/linear/close-mentioned-issues'
    scannable \"\$(seq 600)\" 'a comment' 2>&1
  "

  assert_success
  refute_output --partial "599"
  assert_output --partial "Skipping a comment of 600 lines"
}

@test "closes on merge: a keyword quoted in a backtick span declares nothing" {
  # The incident this guards: review comments on the matcher itself wrote
  # `Closes OPS-1` as an example of the syntax, and the merge closed OPS-1.
  # The text goes in raw, because stripping code is the library's job now.
  run bash -c "
    source '$SHELLOPS_DIR/actions/linear/close-mentioned-issues'
    @arr texts 'A description reading \`Closes OPS-1\` declares it.'
    sources=\"\$(linear__sources_at description \"\$texts\")\"
    @to_json __shown \"\$(linear__closing_ids \"\$(linear__mention_records_in \"\$sources\" OPS)\")\"; println \"\$__shown\"
  "

  assert_success
  assert_struct "[]"
}

@test "closes on merge: a quoted job log declares nothing" {
  fence='```'

  run bash -c "
    source '$SHELLOPS_DIR/actions/linear/close-mentioned-issues'
    log_text=\"\$(printf '%s\n' 'The job reported:' '$fence' '  Closed OPS-299' '$fence')\"
    @arr texts \"\$log_text\"
    sources=\"\$(linear__sources_at description \"\$texts\")\"
    @to_json __shown \"\$(linear__closing_ids \"\$(linear__mention_records_in \"\$sources\" OPS)\")\"; println \"\$__shown\"
  "

  assert_success
  assert_struct "[]"
}

@test "report_unclaimed: names the issues left open" {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

  run bash -c "
    source '$SHELLOPS_DIR/actions/linear/close-mentioned-issues'
    mentioned=\"\$(linear__extract_mentioned_ids 'Closes OPS-1. Also see OPS-2.' OPS)\"
    @arr texts 'Closes OPS-1. Also see OPS-2.'
    sources=\"\$(linear__sources_at description \"\$texts\")\"
    closing=\"\$(linear__closing_ids \"\$(linear__mention_records_in \"\$sources\" OPS)\")\"
    @difference unclaimed \"\$mentioned\" \"\$closing\"
    report_unclaimed \"\$unclaimed\"
  "

  assert_success
  assert_output --partial "left open: OPS-2"
}

@test "report_unclaimed: says nothing when everything was declared" {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

  run report_unclaimed "[]"

  assert_success
  assert_output ""
}

@test "close-mentioned-issues: fails loudly when Linear rejects the API key" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
export FORGE_ADMIN_TOKEN="test-token"
export LINEAR_API_KEY="bad-token"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
# Stand in for Linear rejecting the key (e.g. HTTP 401).
linear__list_teams() { return 1; }
main
EOF
  assert_failure
  assert_output --partial "Linear rejected LINEAR_API_KEY"
}

@test "closes on merge: a declaration of another team's ticket is read when that team is among the keys" {
  source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"
  @arr value "Closes BIZ-7 and OPS-1"
  sources="$(linear__sources_at description "$value")"

  run linear__closing_ids "$(linear__mention_records_in "$sources" "(OPS|BIZ)")"

  assert_success
  assert_struct '["BIZ-7","OPS-1"]'
}

@test "close_mentioned_issues: moves each issue to the Done state of its own team, and says which team has none" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

@obj ops_done ".id" state-ops-done ".name" Done ".type" completed
@arr ops_state_list "$ops_done"
@obj ops_states ".nodes" "$ops_state_list"
@obj ops ".key" OPS ".states" "$ops_states"
@obj biz_done ".id" state-biz-done ".name" Done ".type" completed
@arr biz_state_list "$biz_done"
@obj biz_states ".nodes" "$biz_state_list"
@obj biz ".key" BIZ ".states" "$biz_states"
@arr kaitos_state_list
@obj kaitos_states ".nodes" "$kaitos_state_list"
@obj kaitos ".key" KAITOS ".states" "$kaitos_states"
@arr teams "$ops" "$biz" "$kaitos"

linear__get_issue() { @obj __linear__get_issue__state ".type" started; @obj __linear__get_issue__out ".id" "uuid-$1" ".state" "$__linear__get_issue__state"; println "$__linear__get_issue__out"; }
linear__update_issue_state() { echo "moved $1 to $2"; }

@arr identifiers OPS-1 BIZ-2 KAITOS-3
@obj options ".token" t
close_mentioned_issues "$identifiers" "$teams" "$options"
EOF
  assert_success
  assert_output --partial "moved uuid-OPS-1 to state-ops-done"
  assert_output --partial "moved uuid-BIZ-2 to state-biz-done"
  assert_output --partial "Could not find Done state for team KAITOS, skipping KAITOS-3."
  refute_output --partial "moved uuid-KAITOS-3"
}

@test "close-mentioned-issues: skips when Linear lists no teams, since no text can then name an issue" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
export FORGE_ADMIN_TOKEN="test-token"
export LINEAR_API_KEY="test-linear"
source "$SHELLOPS_DIR/actions/linear/close-mentioned-issues"

collect_review_numbers() { @arr __collect_review_numbers__out; println "$__collect_review_numbers__out"; }
linear__list_teams() { @arr __linear__list_teams__out; println "$__linear__list_teams__out"; }
main
EOF
  assert_success
  assert_output --partial "Linear lists no teams, skipping."
}
