#!/usr/bin/env bats
# Each case runs its script in a child shell, so the expressions inside the
# single-quoted bodies are meant to stay unexpanded here.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# Each case imports the module in a child shell on GitLab, whose adaptor is
# loaded before the review stub so that the stub is the function the facade
# reaches: what is under test is how the module judges what the forge
# answers, never the request underneath. The stub answers for the code
# reviews the fixture pages beside this suite link to.
with_reviews() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
export TEST_DIR="$TEST_DIR"
export SHELLOPS_FORGE=gitlab
export GITLAB_API_BASE="https://gitlab.example.com"
source "$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/linear/reviews.sh"
forge__load_adaptor gitlab

gitlab_get_review() {
  case "\$(@get "\$1" ".review_number")" in
    645|650|507|642) @obj ".state" merged ;;
    495) @obj ".state" closed ;;
    643) @obj ".state" opened ;;
    *) error "GitLab merge request not found"; return 1 ;;
  esac
}

$1
EOF
}

@test "linear__reviews__link: reads the owner, the repository and the number out of a code review link on this forge, and writes the ref as the forge does" {
  run with_reviews '
linear__reviews__link "https://gitlab.example.com/ksoft/shellops/-/merge_requests/645" | jq -c .
'
  assert_success
  assert_output '{"owner":"ksoft","repo":"shellops","review_number":645,"ref":"ksoft/shellops!645"}'
}

@test "linear__reviews__link: a nested group is the owner, and a note or a tab after the number is not part of the code review" {
  run with_reviews '
linear__reviews__link "https://gitlab.example.com/ksoft/operations/agents/-/merge_requests/30#note_12" | jq -c "[.owner, .repo, .ref]"
linear__reviews__link "https://gitlab.example.com/ksoft/operations/agents/-/merge_requests/30/diffs?x=1" | jq -r .ref
'
  assert_success
  assert_line --index 0 '["ksoft/operations","agents","ksoft/operations/agents!30"]'
  assert_line --index 1 "ksoft/operations/agents!30"
}

@test "linear__reviews__link: a link to a job, or a link on another host, names nothing" {
  run with_reviews '
linear__reviews__link "https://gitlab.example.com/ksoft/shellops/-/jobs/54018"
linear__reviews__link "https://gitlab.elsewhere.example/ksoft/shellops/-/merge_requests/645"
println done
'
  assert_success
  assert_output "done"
}

@test "linear__reviews__links: a code review linked twice is listed once, and other links are left out" {
  run with_reviews '
attachments="$(jq -c ".data.issues.nodes[0].attachments.nodes" "$TEST_DIR/fixtures/linear/issues-with-attachment-page-1.json")"
linear__reviews__links "$attachments" | jq -c "[.[] | .ref]"
'
  assert_success
  assert_output '["ksoft/shellops!645","ksoft/shellops!650"]'
}

@test "linear__reviews__state: the forge's word for the code review, and unknown for one it does not answer for" {
  run with_reviews '
linear__reviews__state "$(@obj ".owner" ksoft ".repo" shellops ".review_number" 645)" "$(@obj ".token" t)"
linear__reviews__state "$(@obj ".owner" ksoft ".repo" shellops ".review_number" 643)" "$(@obj ".token" t)"
linear__reviews__state "$(@obj ".owner" ksoft ".repo" shellops ".review_number" 495)" "$(@obj ".token" t)"
linear__reviews__state "$(@obj ".owner" ksoft ".repo" shellops ".review_number" 999)" "$(@obj ".token" t)" 2>/dev/null
'
  assert_success
  assert_line --index 0 "merged"
  assert_line --index 1 "open"
  assert_line --index 2 "closed"
  assert_line --index 3 "unknown"
}

@test "linear__reviews__states: each code review under its ref with the state the forge reports" {
  run with_reviews '
links="$(linear__reviews__links "$(@arr "$(@obj ".url" "https://gitlab.example.com/ksoft/shellops/-/merge_requests/495")" "$(@obj ".url" "https://gitlab.example.com/ksoft/shellops/-/merge_requests/507")")")"
linear__reviews__states "$links" "$(@obj ".token" t)" | jq -c .
'
  assert_success
  assert_output '[{"ref":"ksoft/shellops!495","state":"closed"},{"ref":"ksoft/shellops!507","state":"merged"}]'
}

@test "linear__reviews__verdict: every code review merged is finished" {
  run with_reviews '
linear__reviews__verdict "$(@arr "$(@obj ".ref" a ".state" merged)" "$(@obj ".ref" b ".state" merged)")"
'
  assert_success
  assert_output "finished"
}

@test "linear__reviews__verdict: a code review still open leaves the issue alone, whatever the others are" {
  run with_reviews '
linear__reviews__verdict "$(@arr "$(@obj ".ref" a ".state" merged)" "$(@obj ".ref" b ".state" open)" "$(@obj ".ref" c ".state" closed)")"
'
  assert_success
  assert_output "left_alone"
}

@test "linear__reviews__verdict: no code review on this forge leaves the issue alone" {
  run with_reviews '
linear__reviews__verdict "$(@arr)"
'
  assert_success
  assert_output "left_alone"
}

@test "linear__reviews__verdict: none open and one closed without merging, or unknown, is for a person" {
  run with_reviews '
linear__reviews__verdict "$(@arr "$(@obj ".ref" a ".state" merged)" "$(@obj ".ref" b ".state" closed)")"
linear__reviews__verdict "$(@arr "$(@obj ".ref" a ".state" unknown)")"
'
  assert_success
  assert_line --index 0 "for_a_person"
  assert_line --index 1 "for_a_person"
}

@test "linear__reviews__merged_refs and linear__reviews__unmerged: the merged code reviews by ref, and the others with their state" {
  run with_reviews '
reviews="$(@arr "$(@obj ".ref" a ".state" merged)" "$(@obj ".ref" b ".state" closed)" "$(@obj ".ref" c ".state" unknown)")"
linear__reviews__merged_refs "$reviews" | jq -c .
linear__reviews__unmerged "$reviews" | jq -c .
'
  assert_success
  assert_line --index 0 '["a"]'
  assert_line --index 1 '[{"ref":"b","state":"closed"},{"ref":"c","state":"unknown"}]'
}

@test "linear__reviews__judgement: an issue's attachments, judged: the verdict, the merged refs and the state of each other code review" {
  run with_reviews '
attachments="$(jq -c ".data.issues.nodes[1].attachments.nodes" "$TEST_DIR/fixtures/linear/issues-with-attachment-page-1.json")"
linear__reviews__judgement "$attachments" "$(@obj ".token" t)" | jq -c .
'
  assert_success
  assert_output '{"verdict":"for_a_person","merged":["ksoft/shellops!507"],"unmerged":[{"ref":"ksoft/shellops!495","state":"closed"}]}'
}
