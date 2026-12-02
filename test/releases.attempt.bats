#!/usr/bin/env bats
# Covers lib/releases/_attempt.sh: an attempt against a fixed candidate in a
# clone of a bare origin, earning alpha, beta and rc on records off the
# candidate while landings move the trunk under it; a red tier stopping it
# and a second run resuming at that tier; a failed promotion stopping it
# before the next tier, and a second run promoting that tag; and a name
# another attempt took on another candidate stopping it. The candidate proof
# and the promotion are stubs that record their calls.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  import "$SHELLOPS_DIR/lib/releases/_attempt.sh"

  ORIGIN="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/origin.git")"
  WORK="$(git__fixture_clone "$ORIGIN" "$BATS_TEST_TMPDIR/work")"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json" '."version-format"' '"counter"'
  releases__record__set_latest 0.67.0-dev "$WORK"
  git_w add manifest.json .ops/lock
  git_w commit -q -m "merge: the candidate"
  git_w push -q origin main
  CANDIDATE="$(git_w rev-parse HEAD)"
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
  @obj __manifest__API_CACHE

  # The candidate proof, recorded: green everywhere but on the tier RED names.
  PROVED="$BATS_TEST_TMPDIR/proved"
  : > "$PROVED"
  RED=""
  releases__release_candidate() {
    printf '%s %s\n' "$1" "$2" >> "$PROVED"
    case "$2" in
      *".$RED") return 1 ;;
    esac
    return 0
  }

  # The promotion, as a stub: it records each tag and fails for the tier
  # REFUSED names.
  PUT="$BATS_TEST_TMPDIR/put"
  : > "$PUT"
  REFUSED=""
  releases__release_promote() {
    printf '%s\n' "$1" >> "$PUT"
    case "$1" in
      *".$REFUSED") return 1 ;;
    esac
    return 0
  }
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A landing on the trunk after the candidate: a merge moving main on origin.
land() {
  echo "$1" >> "$WORK/file"
  git_w add file
  git_w commit -q -m "merge: $1"
  git_w push -q origin main
}

origin_tags() {
  git ls-remote --tags "$ORIGIN" | sed 's|.*refs/tags/||' | grep -v '\^{}$' | sort | tr '\n' ' ' | sed 's/ $//'
}

origin_tag_commit() {
  git -C "$WORK" ls-remote origin "refs/tags/$1^{}" | cut -f1
}

@test "releases__attempt__tiers: the tiers above dev that auto-promote-until lets the pipeline earn" {
  @join joined "$(releases__attempt__tiers)" ' '
  assert_equal "$joined" "alpha beta rc"

  json_file_with "$WORK/manifest.json" "$WORK/m.json" '."auto-promote-until"' '"beta"' && mv "$WORK/m.json" "$WORK/manifest.json"
  @obj __manifest__API_CACHE
  @join joined "$(releases__attempt__tiers)" ' '
  assert_equal "$joined" "alpha beta"
}

@test "releases__attempt__release_tag: the last tag the run earned, and the dev tag for a run that earned none" {
  releases__attempt__release_tag tag 0.67.0-4.dev '{"earned":["0.67.0-1.alpha","0.67.0-1.rc"],"stopped":null}'
  assert_equal "$tag" "0.67.0-1.rc"

  releases__attempt__release_tag tag 0.67.0-4.dev '{"earned":[],"stopped":"alpha"}'
  assert_equal "$tag" "0.67.0-4.dev"

  releases__attempt__release_tag tag 0.67.0-4.dev ""
  assert_equal "$tag" "0.67.0-4.dev"
}

@test "releases__attempt__publishes_for: a dev tag and a tag on a tier a run cuts, not a stable tag or a tier a person promotes to" {
  releases__attempt__publishes_for answer 0.67.0-4.dev
  assert_equal "$answer" true
  releases__attempt__publishes_for answer 0.67.0-1.rc
  assert_equal "$answer" true
  releases__attempt__publishes_for answer 0.67.0
  assert_equal "$answer" false
  releases__attempt__publishes_for answer nightly
  assert_equal "$answer" false

  json_file_with "$WORK/manifest.json" "$WORK/m.json" '."auto-promote-until"' '"beta"' && mv "$WORK/m.json" "$WORK/manifest.json"
  @obj __manifest__API_CACHE
  releases__attempt__publishes_for answer 0.67.0-1.rc
  assert_equal "$answer" false
}

@test "releases__attempt__version: the version of the lock's latest at the candidate, and a refusal for a commit with no lock" {
  run releases__attempt__version "$CANDIDATE"
  assert_output "0.67.0"

  run releases__attempt__version "$(git_w rev-list --max-parents=0 HEAD)"
  assert_failure
}

@test "releases__attempt__run: alpha, beta and rc on records off the candidate, while two landings move the trunk" {
  land one
  land two

  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_success
  @get version "$output" '.version'
  assert_equal "$version" "0.67.0"
  @get stopped "$output" '.stopped'
  assert_equal "$stopped" "null"
  @get earned "$output" '.earned'
  @join joined "$earned" ' '
  assert_equal "$joined" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"

  assert_equal "$(origin_tags)" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"
  for tag in 0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc; do
    assert_equal "$(git_w rev-parse "$tag^")" "$CANDIDATE"
    assert_equal "$(releases__record__at "$tag")" "$tag"
  done
  assert_equal "$(cat "$PROVED")" "$(printf '%s 0.67.0-1.alpha\n%s 0.67.0-1.beta\n%s 0.67.0-1.rc' "$CANDIDATE" "$CANDIDATE" "$CANDIDATE")"
  assert_equal "$(cat "$PUT")" "$(printf '0.67.0-1.alpha\n0.67.0-1.beta\n0.67.0-1.rc')"
  assert_equal "$(git -C "$ORIGIN" log -1 --format=%s main)" "merge: two"

  CERTIFIED="$(git -C "$WORK" ls-remote origin refs/heads/certified | cut -f1)"
  git_w fetch -q origin certified
  assert_equal "$(git_w rev-parse "$CERTIFIED^{tree}")" "$(git_w rev-parse '0.67.0-1.rc^{tree}')"
  assert_equal "$(git_w rev-parse "$CERTIFIED^")" "$(git_w rev-parse '0.67.0-1.rc^{commit}')"
}

@test "releases__attempt__run: a red tier stops the attempt with the tiers before it standing, and the next run resumes there" {
  RED=beta
  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_failure
  @get stopped "$output" '.stopped'
  assert_equal "$stopped" "beta"
  @get earned "$output" '.earned'
  @join joined "$earned" ' '
  assert_equal "$joined" "0.67.0-1.alpha"
  assert_equal "$(origin_tags)" "0.67.0-1.alpha"
  assert_equal "$(git -C "$WORK" ls-remote origin refs/heads/certified | wc -l)" "0"
  ALPHA="$(origin_tag_commit 0.67.0-1.alpha)"

  RED=""
  : > "$PROVED"
  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_success
  @get output_earned "$output" '.earned'
  @join joined "$output_earned" ' '
  assert_equal "$joined" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"
  assert_equal "$(origin_tags)" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"
  assert_equal "$(origin_tag_commit 0.67.0-1.alpha)" "$ALPHA"
  assert_equal "$(cat "$PROVED")" "$(printf '%s 0.67.0-1.beta\n%s 0.67.0-1.rc' "$CANDIDATE" "$CANDIDATE")"
  assert_equal "$(git -C "$WORK" ls-remote origin refs/heads/certified | wc -l)" "1"
}

@test "releases__attempt__run: a failed beta promotion stops the attempt with no rc tag, and the next run promotes the same beta and cuts rc" {
  REFUSED=beta
  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_failure
  [[ "$stderr" == *"0.67.0-1.beta could not be promoted to the beta sites"* ]]
  @get stopped "$output" '.stopped'
  assert_equal "$stopped" "beta"
  @get earned "$output" '.earned'
  @join joined "$earned" ' '
  assert_equal "$joined" "0.67.0-1.alpha"
  assert_equal "$(origin_tags)" "0.67.0-1.alpha 0.67.0-1.beta"
  assert_equal "$(cat "$PUT")" "$(printf '0.67.0-1.alpha\n0.67.0-1.beta')"
  assert_equal "$(git -C "$WORK" ls-remote origin refs/heads/certified | wc -l)" "0"
  BETA="$(origin_tag_commit 0.67.0-1.beta)"

  REFUSED=""
  : > "$PROVED"
  : > "$PUT"
  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_success
  @get output_earned "$output" '.earned'
  @join joined "$output_earned" ' '
  assert_equal "$joined" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"
  assert_equal "$(origin_tags)" "0.67.0-1.alpha 0.67.0-1.beta 0.67.0-1.rc"
  assert_equal "$(origin_tag_commit 0.67.0-1.beta)" "$BETA"
  assert_equal "$(cat "$PROVED")" "$CANDIDATE 0.67.0-1.rc"
  assert_equal "$(cat "$PUT")" "$(printf '0.67.0-1.alpha\n0.67.0-1.beta\n0.67.0-1.rc')"
}

@test "releases__attempt__run: a name another attempt took on another candidate stops this one" {
  land one
  OTHER="$(git_w rev-parse HEAD)"
  # Another attempt, on the landing after this candidate, earns alpha between
  # this run's read of the tags and its publish.
  eval "original_$(declare -f releases__record__publish)"
  releases__record__publish() {
    if [ ! -e "$BATS_TEST_TMPDIR/raced" ]; then
      : > "$BATS_TEST_TMPDIR/raced"
      git__fixture_clone "$ORIGIN" "$BATS_TEST_TMPDIR/other" >/dev/null
      GIT_REPO="$BATS_TEST_TMPDIR/other" PROJ="$BATS_TEST_TMPDIR/other" releases__record__write "$OTHER" 0.67.0-1.alpha >/dev/null
      git -C "$BATS_TEST_TMPDIR/other" push -q origin refs/tags/0.67.0-1.alpha
    fi
    original_releases__record__publish "$@"
  }

  run --separate-stderr releases__attempt__run "$CANDIDATE"
  assert_failure
  [[ "$stderr" == *"another attempt earned the name on a different candidate"* ]]
  @get stopped "$output" '.stopped'
  assert_equal "$stopped" "alpha"
  assert_equal "$(origin_tags)" "0.67.0-1.alpha"
  assert_equal "$(git_w rev-parse "0.67.0-1.alpha^")" "$OTHER"
}
