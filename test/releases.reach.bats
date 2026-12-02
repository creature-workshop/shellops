#!/usr/bin/env bats
# Covers lib/releases/reach.sh: a version put at a site on the ladder the
# manifest declares, the tag pushed to the site's repository and its branch
# moved to the commit, a site the rung does not name taking nothing, a site
# naming no kind taking nothing, a project with no ladder putting nothing;
# a promotion walking every site the rung names, in the ladder's order; and
# release files that cannot be named stopping a promotion before any site.
# A release site's forge is recorded too.
# The ladders are shellops' own and two fixtures. The git primitives are
# recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/releases/reach.sh"
  import "$SHELLOPS_DIR/lib/releases/_release_site.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
  cd "$WORK" || return 1

  MOVES="$BATS_TEST_TMPDIR/moves"
  PUSHES="$BATS_TEST_TMPDIR/pushes"
  : > "$MOVES"
  : > "$PUSHES"
  git__force_move_branch() { printf '%s %s %s\n' "$1" "$2" "$4" >> "$MOVES"; }
  git__remote_branch_tip() { :; }
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; }
  git__remote_set() { :; }
  git__authorize_host() { :; }
  # A release site's forge and notes are recorded and stubbed, not asked.
  RELEASES="$BATS_TEST_TMPDIR/releases"
  : > "$RELEASES"
  releases__mirror__notes() { @copy "$1" "the notes"; }
  forge__publish_release() {
    @get published_forge "$1" '.forge'
    @get published_tag "$1" '.tag'
    printf '%s %s\n' "$published_forge" "$published_tag" >> "$RELEASES"
  }
  # The release files the provenance check masks; the fixture repository
  # declares no ecosystem, so there are none to name.
  releases__release_files() {
    @arr no_files
    println "$no_files"
  }
  promotion__load_ladders "$SHELLOPS_DIR/.scripts"
  load_fixture_ladders
  LADDER=short
  manifest__get() { case "$1" in promotion) echo "$LADDER" ;; esac; }

  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A repository with one commit on main.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
}

tag_head() {
  git_w tag -a -m "$1" "$1"
}

head_sha() {
  git_w rev-parse HEAD
}

load_fixture_ladders() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$TEST_DIR/fixtures/promotion/cloud.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion__load_ladders "$BATS_TEST_TMPDIR"
}

@test "releases__release_reach: a dev tag reaches nothing at preview, and pushes nothing" {
  tag_head 1.2.0-dev.3

  run releases__release_reach preview 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag reaches nothing at preview."
  assert_equal "$(cat "$MOVES")" ""
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_reach: an rc tag is pushed to origin, then preview there moves to its commit, the site put at as written" {
  tag_head 1.2.0-rc.1

  run releases__release_reach preview 1.2.0-rc.1
  assert_success
  assert_output --partial "Pushed 1.2.0-rc.1 to origin (origin)."
  assert_output --partial "Moved preview on origin: (none) -> $(head_sha)."
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-rc.1"
  assert_equal "$(cat "$MOVES")" "origin preview $(head_sha)"
}

@test "releases__release_reach: a site the rung does not name takes nothing" {
  tag_head 1.2.0-rc.1

  run releases__release_reach released 1.2.0-rc.1
  assert_success
  assert_output --partial "A rc tag reaches nothing at released."
  assert_equal "$(cat "$MOVES")" ""
}

@test "releases__release_reach and releases__release_promote: a project that declares no ladder puts nothing anywhere" {
  LADDER=""
  tag_head 1.2.0-rc.1

  run releases__release_reach preview 1.2.0-rc.1
  assert_success
  assert_output --partial "No ladder is declared, so nothing is put at preview."

  run releases__release_promote 1.2.0-rc.1
  assert_success
  assert_output --partial "No ladder is declared, so a 1.2.0-rc.1 tag is put nowhere."
  assert_equal "$(cat "$MOVES")" ""
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_reach: on the shellops ladder, a beta tag reaches main on a staging copy, the tag pushed there first" {
  LADDER=shellops
  tag_head 1.2.0-beta.1

  run releases__release_reach staging-github-main 1.2.0-beta.1
  assert_success
  assert_equal "$(cat "$PUSHES")" "staging-github 1.2.0-beta.1"
  assert_equal "$(cat "$MOVES")" "staging-github main $(head_sha)"
}

@test "releases__release_reach: on the shellops ladder, an rc tag reaches preview at a public copy" {
  LADDER=shellops
  tag_head 1.2.0-rc.1

  run releases__release_reach public-gitlab-preview 1.2.0-rc.1
  assert_success
  assert_equal "$(cat "$MOVES")" "public-gitlab preview $(head_sha)"
}

@test "releases__release_reach: a repository that refuses the tag stops the put" {
  LADDER=shellops
  tag_head 1.2.0-beta.1
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; return 1; }

  run releases__release_reach staging-gitlab-main 1.2.0-beta.1
  assert_failure
  assert_output --partial "gitlab (staging-gitlab) refused the tag 1.2.0-beta.1."
  assert_equal "$(cat "$MOVES")" ""
}

@test "releases__release_reach: a repository whose token is unset is refused before anything is pushed" {
  LADDER=shellops
  tag_head 1.2.0-beta.1
  unset GITLAB_PROMOTION_TOKEN

  run releases__release_reach staging-gitlab-main 1.2.0-beta.1
  assert_failure
  assert_output --partial "GITLAB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$PUSHES")" ""
}

@test "releases__release_reach: a site naming no kind takes nothing, and no tag is pushed" {
  LADDER=cloud
  tag_head 1.2.0

  run releases__release_reach production 1.2.0
  assert_success
  assert_output --partial "production names no kind; nothing is put there."
  assert_equal "$(cat "$PUSHES")" ""
  assert_equal "$(cat "$MOVES")" ""
}

@test "releases__release_reach: a version on a rung the ladder does not climb is refused" {
  LADDER=short
  tag_head 1.2.0-beta.1

  run releases__release_reach preview 1.2.0-beta.1
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."
  assert_equal "$(cat "$MOVES")" ""
}

@test "releases__release_reach: a version no tag records is refused" {
  run releases__release_reach staging 9.9.9
  assert_failure
  assert_output --partial "no tag records 9.9.9"
}

@test "releases__release_promote: a beta tag reaches staging on origin and main on both staging copies, in the ladder's order" {
  LADDER=shellops
  tag_head 1.2.0-beta.1

  run releases__release_promote 1.2.0-beta.1
  assert_success
  assert_output --partial "A beta tag reaches origin-staging, staging-gitlab-main, staging-github-main."
  assert_equal "$(cat "$PUSHES")" "origin 1.2.0-beta.1
staging-gitlab 1.2.0-beta.1
staging-github 1.2.0-beta.1"
  assert_equal "$(cat "$MOVES")" "origin staging $(head_sha)
staging-gitlab main $(head_sha)
staging-github main $(head_sha)"
}

@test "releases__release_promote: a stable tag reaches every site, main on the public copies and then a release on each" {
  LADDER=shellops
  tag_head 1.2.0

  run releases__release_promote 1.2.0
  assert_success
  assert_equal "$(tail -n1 "$MOVES")" "public-github main $(head_sha)"
  assert_equal "$(wc -l < "$MOVES")" "9"
  assert_equal "$(cat "$RELEASES")" "gitlab 1.2.0
github 1.2.0"
}

@test "releases__release_promote: a refused site stops the sites after it" {
  LADDER=shellops
  tag_head 1.2.0-beta.1
  git__push_tag() { printf '%s %s\n' "$1" "$2" >> "$PUSHES"; [ "$1" != staging-gitlab ]; }

  run releases__release_promote 1.2.0-beta.1
  assert_failure
  assert_equal "$(cat "$MOVES")" "origin staging $(head_sha)"
}

@test "releases__release_promote: release files that cannot be named stop the promotion before any site" {
  LADDER=shellops
  tag_head 1.2.0-beta.1
  releases__release_files() { error "cargo ecosystem: cargo is not on PATH"; return 1; }

  run releases__release_promote 1.2.0-beta.1
  assert_failure
  assert_output --partial "cargo is not on PATH"
  assert_equal "$(cat "$PUSHES")" ""
  assert_equal "$(cat "$MOVES")" ""
}

@test "releases__release_promote: a dev tag reaches no site" {
  tag_head 1.2.0-dev.3

  run releases__release_promote 1.2.0-dev.3
  assert_success
  assert_output --partial "A dev tag reaches no site."
  assert_equal "$(cat "$PUSHES")" ""
}
