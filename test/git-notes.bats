#!/usr/bin/env bats
# Covers lib/git/notes.sh: a note written under its own ref and read back,
# the commits that carry one, and the newest carrier on a head's history.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/notes.sh"

  TMPROOT="$(mktemp -d)"
  REF=refs/notes/under-test
  make_repo
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c commit.gpgSign=false "$@"
}

# A repository whose main holds A then B, with a branch side off A holding S.
make_repo() {
  WORK="$TMPROOT/work"

  git init -q -b main "$WORK"
  git -C "$WORK" config user.email t@t
  git -C "$WORK" config user.name t
  echo a > "$WORK/a"; git_w add a; git_w commit -q -m A
  A="$(git_w rev-parse HEAD)"
  git_w checkout -q -b side
  echo s > "$WORK/s"; git_w add s; git_w commit -q -m S
  S="$(git_w rev-parse HEAD)"
  git_w checkout -q main
  echo b > "$WORK/b"; git_w add b; git_w commit -q -m B
  B="$(git_w rev-parse HEAD)"
}

note_file() {
  printf '%s\n' "$1" > "$TMPROOT/note"
  printf '%s\n' "$TMPROOT/note"
}

@test "git__notes__write / git__notes__read: a note written under the ref reads back from its commit" {
  run git__notes__write "$REF" "$A" "$(note_file '{"at":"A"}')"
  assert_success
  assert_output ""

  run git__notes__read "$REF" "$A"
  assert_success
  assert_struct '{"at":"A"}'
}

@test "git__notes__write: a second write replaces the note" {
  git__notes__write "$REF" "$A" "$(note_file first)"
  git__notes__write "$REF" "$A" "$(note_file second)"

  run git__notes__read "$REF" "$A"
  assert_output "second"
}

@test "git__notes__read: fails for a commit carrying no note, and for a ref that does not exist" {
  run git__notes__read "$REF" "$A"
  assert_failure
  assert_output ""

  git__notes__write "$REF" "$A" "$(note_file x)"
  run git__notes__read "$REF" "$B"
  assert_failure
  assert_output ""
}

@test "git__notes__commits: the commits carrying a note; nothing when the ref does not exist" {
  run git__notes__commits "$REF"
  assert_success
  assert_output ""

  git__notes__write "$REF" "$A" "$(note_file x)"
  git__notes__write "$REF" "$S" "$(note_file y)"
  run git__notes__commits "$REF"
  assert_success
  assert_line "$A"
  assert_line "$S"
  refute_line "$B"
}

@test "git__notes__newest: the newest noted commit on the head's history" {
  git__notes__write "$REF" "$A" "$(note_file x)"
  git__notes__write "$REF" "$B" "$(note_file y)"

  run git__notes__newest "$REF" main
  assert_success
  assert_output "$B"
}

@test "git__notes__newest: a note off the head's history is passed over for one on it" {
  git__notes__write "$REF" "$A" "$(note_file x)"
  git__notes__write "$REF" "$S" "$(note_file y)"

  run git__notes__newest "$REF" main
  assert_success
  assert_output "$A"
}

@test "git__notes__newest: nothing when no commit on the history carries a note" {
  run git__notes__newest "$REF" main
  assert_success
  assert_output ""

  git__notes__write "$REF" "$S" "$(note_file y)"
  run git__notes__newest "$REF" main
  assert_success
  assert_output ""
}

# A bare remote the repository knows as origin, holding main.
add_origin() {
  REMOTE="$TMPROOT/elsewhere.git"
  git init -q --bare -b main "$REMOTE"
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
}

# Leaves <text> as the note on <commit> at origin, and no notes in the clone.
note_at_origin_only() {
  git__notes__write "$REF" "$1" "$(note_file "$2")"
  git_w push -q origin "$REF"
  git_w update-ref -d "$REF"
}

@test "git__notes__fetch: brings the remote's notes into a clone that holds none" {
  add_origin
  note_at_origin_only "$A" theirs

  run git__notes__fetch origin "$REF"
  assert_success
  assert_equal "$(git__notes__read "$REF" "$A")" theirs
}

@test "git__notes__fetch: a note the clone wrote and has not pushed stays, beside the remote's" {
  add_origin
  note_at_origin_only "$A" theirs
  git__notes__write "$REF" "$B" "$(note_file ours)"

  run git__notes__fetch origin "$REF"
  assert_success
  assert_equal "$(git__notes__read "$REF" "$A")" theirs
  assert_equal "$(git__notes__read "$REF" "$B")" ours

  run git_w push -q origin "$REF"
  assert_success
}

@test "git__notes__fetch: a clone ahead of the remote keeps every note it holds" {
  add_origin
  git__notes__write "$REF" "$A" "$(note_file pushed)"
  git_w push -q origin "$REF"
  git__notes__write "$REF" "$B" "$(note_file unpushed)"

  run git__notes__fetch origin "$REF"
  assert_success
  assert_equal "$(git__notes__read "$REF" "$A")" pushed
  assert_equal "$(git__notes__read "$REF" "$B")" unpushed
}

@test "git__notes__fetch: when both hold a note on one commit, the clone's note stays" {
  add_origin
  note_at_origin_only "$A" theirs
  git__notes__write "$REF" "$A" "$(note_file ours)"

  run git__notes__fetch origin "$REF"
  assert_success
  assert_equal "$(git__notes__read "$REF" "$A")" ours
}

@test "git__notes__fetch: fails for a ref the remote lacks" {
  add_origin

  run git__notes__fetch origin refs/notes/nowhere
  assert_failure
}
