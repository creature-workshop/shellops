#!/usr/bin/env bats
# Covers the comment an action owns: which comment is its own, and what a sync
# does to a review that has none, has a stale one, or already has the right one.
#
# The writers are stubbed rather than mocked at the transport, since what matters
# here is which one gets called and with what body -- the facade's own tests
# cover the requests those two make.
#
# SC2016 is waived because each case is a single-quoted script the child shell
# expands, not this one: $marker and $options are the child's variables.
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# Imports the module in a child shell, with the two writers replaced by stubs
# that report what they were handed, and runs $1 against it.
with_managed_comment() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/managed_comment.sh"

forge__create_review_comment() {
  printf 'created: %s\n' "\$2" >&2
  @obj created '.id' '77'
  println "\$created"
}

forge__update_review_comment() {
  @get comment_id "\$1" '.comment_id'
  printf 'updated %s: %s\n' "\$comment_id" "\$2" >&2
  @obj updated '.id' "\$comment_id"
  println "\$updated"
}

forge__delete_review_comment() {
  @get comment_id "\$1" '.comment_id'
  printf 'deleted %s\n' "\$comment_id" >&2
}

marker='<!-- shellops:linear-prompt -->'
@obj options '.review_number' '42' '.token' 'x'
$1
EOF
}

@test "managed comment: a body carrying the marker is ours" {
  run with_managed_comment '
@obj comment ".body" "$marker
listing"
forge__is_managed_comment "$comment" "$marker"
'
  assert_success
}

@test "managed comment: an authored body is not ours" {
  run with_managed_comment '
@obj comment ".body" "OPS-51 covers this"
forge__is_managed_comment "$comment" "$marker" && exit 1
exit 0
'
  assert_success
}

@test "managed comment: a body that only mentions the marker is not ours" {
  run with_managed_comment '
@obj comment ".body" "A second panel would be \`$marker\` beside this one."
forge__is_managed_comment "$comment" "$marker" && exit 1
exit 0
'
  assert_success
}

@test "managed comment: a quoted marker does not make a reply ours" {
  run with_managed_comment '
@obj comment ".body" "> $marker
> listing

Rewrote that by hand."
forge__is_managed_comment "$comment" "$marker" && exit 1
exit 0
'
  assert_success
}

@test "managed comment: find prefers the earliest of two of ours" {
  run with_managed_comment '
@obj first ".id" "1001" ".body" "$marker
first"
@obj second ".id" "1002" ".body" "$marker
racer"
@arr all "$first" "$second"
@get __shown "$(forge__find_managed_comment "$all" "$marker")" .id; println "$__shown"
'
  assert_success
  assert_output "1001"
}

@test "managed comment: find picks ours out of a review's comments" {
  run with_managed_comment '
@obj first ".id" "1001" ".body" "OPS-51"
@obj second ".id" "1002" ".body" "$marker
listing"
@arr all "$first" "$second"
@get __shown "$(forge__find_managed_comment "$all" "$marker")" .id; println "$__shown"
'
  assert_success
  assert_output "1002"
}

@test "managed comment: find prints nothing when we have not posted yet" {
  run with_managed_comment '
@obj first ".id" "1001" ".body" "OPS-51"
@arr all "$first"
@defined "$(forge__find_managed_comment "$all" "$marker")" && exit 1
exit 0
'
  assert_success
}

@test "managed comment: sync posts one under the marker when there is none" {
  run with_managed_comment '
@arr none
forge__sync_managed_comment "$options" "$none" "$marker" "listing"
'
  assert_success
  assert_output --partial "created: $(printf '<!-- shellops:linear-prompt -->\nlisting')"
  assert_output --partial "77"
}

@test "managed comment: sync rewrites the one already there when the body changed" {
  run with_managed_comment '
@obj stale ".id" "1001" ".body" "$marker
stale"
@arr all "$stale"
forge__sync_managed_comment "$options" "$all" "$marker" "listing"
'
  assert_success
  assert_output --partial "updated 1001: $(printf '<!-- shellops:linear-prompt -->\nlisting')"
  refute_output --partial "created:"
}

@test "managed comment: sync leaves an unchanged comment alone and writes nothing" {
  run with_managed_comment '
@obj current ".id" "1001" ".body" "$marker
listing"
@arr all "$current"
forge__sync_managed_comment "$options" "$all" "$marker" "listing"
'
  assert_success
  assert_output ""
}

@test "managed comment: delete takes ours off and names it" {
  run with_managed_comment '
@obj first ".id" "1001" ".body" "OPS-51"
@obj second ".id" "1002" ".body" "$marker
listing"
@arr all "$first" "$second"
forge__delete_managed_comment "$options" "$all" "$marker"
'
  assert_success
  assert_output --partial "deleted 1002"
  assert_output --partial "1002"
}

@test "managed comment: delete is a no-op when we never posted one" {
  run with_managed_comment '
@obj first ".id" "1001" ".body" "OPS-51"
@arr all "$first"
forge__delete_managed_comment "$options" "$all" "$marker"
'
  assert_success
  assert_output ""
}
