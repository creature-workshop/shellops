#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/lint/run.sh"

  # A fresh project directory per case, outside any test tree: BATS_TEST_TMPDIR
  # sits at <run tmpdir>/test/<n>, and most checks skip test paths.
  PROJ_DIR="$BATS_RUN_TMPDIR/lint-cli/$BATS_TEST_NUMBER"
}

# Writes <content> to <name> under PROJ_DIR and echoes the path.
project_file() {
  __project_file__path="$PROJ_DIR/${1}"
  mkdir -p "$(dirname "$__project_file__path")"
  cat > "$__project_file__path"
  printf '%s' "$__project_file__path"
}

# Runs cli/lint from the fixture project, as a hook would, with PROJ pointed
# at it.
lint() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/lint" "$@"
}

# Creates a git repository at PROJ_DIR whose one commit holds <name> with
# <baseline> content, then stages <staged> content over it.
stage_over_baseline() {
  mkdir -p "$PROJ_DIR/$(dirname "$1")"
  git -C "$PROJ_DIR" init -q
  git -C "$PROJ_DIR" config user.email t@example.com
  git -C "$PROJ_DIR" config user.name tester

  printf '%s\n' "$2" > "$PROJ_DIR/$1"
  git -C "$PROJ_DIR" add "$1"
  git -C "$PROJ_DIR" commit -qm baseline

  printf '%s\n' "$3" > "$PROJ_DIR/$1"
  git -C "$PROJ_DIR" add "$1"
}

@test "lint_run: runs every check over the files it reads and reports each" {
  __f="$(project_file lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
   printf 'true\n'
}
FIX
)"
  __listing="$(PROJ="$PROJ_DIR" lint_select_named '{}' "$__f")"

  run lint_run "$(@obj '.added_only' false '.config' '{}')" "$(@arr)" "$__listing"
  assert_failure
  assert_output --partial "Comments describe what the code does now"
  assert_output --partial "Doc blocks state the contract"
  assert_output --partial "indentation is not a multiple of 2"
}

@test "lint_run: a selection narrows the run to the checks named" {
  __f="$(project_file lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"
  __listing="$(PROJ="$PROJ_DIR" lint_select_named '{}' "$__f")"

  run lint_run "$(@obj '.added_only' false '.config' '{}')" "$(@arr backward-reference)" "$__listing"
  assert_failure
  assert_output --partial "Comments describe what the code does now"
  refute_output --partial "Doc blocks state the contract"
}

@test "lint_run: a check held to new lines is skipped in a full run and named once" {
  __f="$(project_file lib/raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"
  __listing="$(PROJ="$PROJ_DIR" lint_select_named '{}' "$__f")"

  run lint_run "$(@obj '.added_only' false '.config' '{"added_only":["raw-jq"]}')" "$(@arr)" "$__listing"
  assert_success
  assert_output --partial "held to new lines only, per lint.json added_only: raw-jq"
  refute_output --partial "Raw jq/opx"
}

@test "lint_run: returns 0 with nothing to say for a clean file" {
  __f="$(project_file lib/clean.sh <<'FIX'
#!/bin/sh

: <<'DOC'
Prints a greeting.
DOC
greet() {
  printf 'hi\n'
}
FIX
)"
  __listing="$(PROJ="$PROJ_DIR" lint_select_named '{}' "$__f")"

  run lint_run "$(@obj '.added_only' false '.config' '{}')" "$(@arr)" "$__listing"
  assert_success
  assert_output ""
}

@test "cli: --list prints every registered check with its languages, scopes and rule" {
  run "$SHELLOPS_DIR/cli/lint" --list
  assert_success
  assert_line --regexp '^indent +shell +code, tests +Leading whitespace'
  assert_line --regexp '^banner-comment +shell, awk, jq +code, tests '
  assert_line --regexp '^awk-style +awk +code +awk control-flow'
}

@test "cli: --help prints the usage" {
  run "$SHELLOPS_DIR/cli/lint" --help
  assert_success
  assert_output --partial "Usage: ops lint"
}

@test "cli: rejects an unknown option and a --check with no value" {
  run "$SHELLOPS_DIR/cli/lint" --bogus
  assert_failure
  assert_output --partial "Unknown option: --bogus"

  run "$SHELLOPS_DIR/cli/lint" --check
  assert_failure
  assert_output --partial "Missing value for --check"
}

@test "cli: --check rejects unknown names, listing the known ones" {
  run "$SHELLOPS_DIR/cli/lint" --check bogus --check indent --check nope
  assert_failure
  assert_output --partial "Unknown --check name: bogus, nope"
  assert_output --partial "Expected one of: awk-style banner-comment"
}

@test "cli: --check narrows to the checks named, repeatable" {
  __f="$(project_file lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"

  run lint --check doc-block-tracker "$__f"
  assert_failure
  assert_output --partial "Doc blocks state the contract"
  refute_output --partial "Comments describe what the code does now"

  run lint --check doc-block-tracker --check backward-reference "$__f"
  assert_failure
  assert_output --partial "Doc blocks state the contract"
  assert_output --partial "Comments describe what the code does now"
}

@test "cli: reads \$PROJ/lint.json and holds its added_only checks to new lines" {
  __f="$(project_file lib/raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"
  echo '{"added_only":["raw-jq"]}' > "$PROJ_DIR/lint.json"

  run lint "$__f"
  assert_success
  assert_output --partial "held to new lines only, per lint.json added_only: raw-jq"

  run lint --check raw-jq "$__f"
  assert_success
  assert_output --partial "held to new lines only"
}

@test "cli: a malformed lint.json ends the run" {
  __f="$(project_file lib/clean.sh <<'FIX'
true
FIX
)"
  echo '{"indent":{"width":"two"}}' > "$PROJ_DIR/lint.json"

  run lint "$__f"
  assert_failure
  refute_output --partial "clean.sh"
}

@test "cli: --added-only reports only the lines the staged diff added and runs the held checks" {
  stage_over_baseline lib/mod.sh 'build() {
  acc="{}"
}' 'build() {
  acc="{}"
  jq -r .name data.json
}'
  echo '{"added_only":["raw-jq"]}' > "$PROJ_DIR/lint.json"

  run lint --added-only lib/mod.sh
  assert_failure
  assert_output --partial 'lib/mod.sh:3:'
  assert_output --partial "New raw jq/opx is not allowed"
  refute_output --partial 'lib/mod.sh:2:'
  refute_output --partial "held to new lines only"
}

@test "cli: --added-only accepts an absolute path to the staged file" {
  stage_over_baseline lib/mod.sh 'build() {
  printf x
}' 'build() {
  printf x
  extra="{}"
}'

  run lint --added-only --check empty-literals "$PROJ_DIR/lib/mod.sh"
  assert_failure
  assert_output --partial 'lib/mod.sh:3:'
}

@test "cli: skips a named file that is not a shell, awk, or jq source" {
  __f="$(project_file notes.md <<'FIX'
# ==========================================================================
FIX
)"

  run lint "$__f"
  assert_success
  assert_output ""
}

@test "cli: a check that polices test trees sees a bats file; one that does not, skips it" {
  __f="$(project_file test/thing.bats <<'FIX'
# ==========================================================================
# cases
# ==========================================================================
: <<'DOC'
Formerly a helper.
DOC
@test "x" {
  true
}
FIX
)"

  run lint "$__f"
  assert_failure
  assert_output --partial "Banner comments draw a boundary"
  refute_output --partial "Comments describe what the code does now"
}

@test "cli: an excluded directory is skipped for a named path under PROJ" {
  __f="$(project_file planning/proto.sh <<'FIX'
build() {
   printf x
}
FIX
)"
  echo '{"exclude":["planning"]}' > "$PROJ_DIR/lint.json"

  run lint "$__f"
  assert_success
  assert_output ""
}

@test "cli: refuses a path containing a newline rather than skipping it" {
  __f="$(printf '%s/bad\nname.sh' "$BATS_TEST_TMPDIR")"
  printf 'true\n' > "$__f"

  run "$SHELLOPS_DIR/cli/lint" "$__f"
  assert_failure
  assert_output --partial "Cannot lint a path containing a newline or tab"
}

@test "cli: with no files, sweeps the tracked sources under PROJ" {
  __odd="$(printf 'build() {\n   printf x\n}')"
  stage_over_baseline lib/mod.sh "$__odd" "$__odd
# tracked, not staged"
  git -C "$PROJ_DIR" commit -qm staged

  run lint --check indent
  assert_failure
  assert_output --partial "lib/mod.sh:2:"
}

@test "shim: cli/comment-lint runs the comment checks and nothing else" {
  __f="$(project_file lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".
DOC
is_valid() {
   printf 'true\n'
}
FIX
)"

  PROJ="$PROJ_DIR" run "$SHELLOPS_DIR/cli/comment-lint" "$__f"
  assert_failure
  assert_output --partial "Comments describe what the code does now"
  refute_output --partial "indentation is not a multiple of 2"
}

@test "shim: a --check of its own narrows a shim to that check" {
  __f="$(project_file lib/messy.sh <<'FIX'
: <<'DOC'
Reports whether the version parses, formerly "is_semver".

TODO(OPS-237): the builtin duplicates this.
DOC
is_valid() {
  printf 'true\n'
}
FIX
)"

  PROJ="$PROJ_DIR" run "$SHELLOPS_DIR/cli/comment-lint" --check doc-block-tracker "$__f"
  assert_failure
  assert_output --partial "Doc blocks state the contract"
  refute_output --partial "Comments describe what the code does now"
}

@test "shim: cli/indent-check --help prints the ops lint usage" {
  run "$SHELLOPS_DIR/cli/indent-check" --help
  assert_success
  assert_output --partial "Usage: ops lint"
}
