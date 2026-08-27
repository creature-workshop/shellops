#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/ci-template-lint"
  CATALOG="$SHELLOPS_DIR/test/fixtures/ci-template"
  BASE="$CATALOG/base/template.yml"
  MEMBER="$CATALOG/member/template.yml"
  NO_INPUTS="$CATALOG/no-inputs/template.yml"
  REDEFINES="$CATALOG/redefines/template.yml"
}

fixture() {
  __fixture__path="$BATS_TEST_TMPDIR/${1}"
  mkdir -p "$(dirname "$__fixture__path")"
  cat > "$__fixture__path"
  printf '%s' "$__fixture__path"
}

# ==========================================================================
# lint_ci_templates -- accepts a clean catalog
# ==========================================================================

@test "lint_ci_templates: accepts a catalog whose only before_script is the base's" {
  run lint_ci_templates "$BASE" "$BASE" "$MEMBER"
  assert_success
  assert_output ""
}

@test "lint_ci_templates: accepts a member with no before_script of any kind" {
  run lint_ci_templates "" "$MEMBER"
  assert_success
  assert_output ""
}

# ==========================================================================
# lint_ci_templates -- the spec.inputs rule
# ==========================================================================

@test "lint_ci_templates: flags a template whose spec declares no inputs" {
  run lint_ci_templates "" "$NO_INPUTS"
  assert_failure
  assert_output --partial "no-inputs/template.yml:1:"
  assert_output --partial "no spec.inputs block"
}

@test "lint_ci_templates: flags a template with no spec document at all" {
  __f="$(fixture jobs-only.yml <<'FIX'
"ksoft/shell/lint":
  script:
    - echo hi
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "no spec.inputs block"
}

@test "lint_ci_templates: accepts spec.inputs written as a flow mapping" {
  __f="$(fixture flow-spec.yml <<'FIX'
spec:
  inputs: {stage: {default: linting}}
---
"ksoft/shell/lint":
  script:
    - echo hi
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: accepts a spec opened by a leading document marker" {
  __f="$(fixture leading-marker.yml <<'FIX'
---
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint":
  script:
    - echo hi
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: does not count an inputs block outside the spec document" {
  __f="$(fixture late-inputs.yml <<'FIX'
spec:
  description: no inputs here
---
include:
  - local: /templates/base/template.yml
    inputs:
      image: ubuntu:22.04
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "no spec.inputs block"
}

# ==========================================================================
# lint_ci_templates -- the before_script rule
# ==========================================================================

@test "lint_ci_templates: flags a member that defines a job-level before_script" {
  run lint_ci_templates "$BASE" "$REDEFINES"
  assert_failure
  assert_output --partial "redefines/template.yml:12:"
  assert_output --partial "defines before_script"
}

@test "lint_ci_templates: names the job the before_script was found under" {
  run lint_ci_templates "$BASE" "$REDEFINES"
  assert_failure
  assert_output --partial "job '\$[[ inputs.job-name ]]' defines before_script"
}

@test "lint_ci_templates: flags a before_script the base defines when it is not the base" {
  run lint_ci_templates "" "$BASE"
  assert_failure
  assert_output --partial "job '.base' defines before_script"
}

@test "lint_ci_templates: exempts only the template named as the base" {
  run lint_ci_templates "$BASE" "$BASE" "$REDEFINES"
  assert_failure
  assert_output --partial "redefines/template.yml"
  refute_output --partial "base/template.yml"
}

@test "lint_ci_templates: a default: before_script gets the pipeline-wide charge" {
  __f="$(fixture default-override.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
default:
  before_script:
    - echo hi
"$[[ inputs.job-name ]]":
  stage: $[[ inputs.stage ]]
FIX
  )"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "'default:' sets a pipeline-wide before_script"
  refute_output --partial "job 'default'"
}

@test "lint_ci_templates: flags a quoted before_script key" {
  __f="$(fixture quoted-key.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint":
  "before_script":
    - echo nope
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "defines before_script"
}

@test "lint_ci_templates: a trailing comment on the job key does not hide its body" {
  __f="$(fixture commented-key.yml <<'FIX'
spec:
  inputs:  # what this template takes
    stage:
      default: linting
---
"ksoft/shell/lint":  # the lint job
  before_script:
    - echo nope
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "defines before_script"
  refute_output --partial "no spec.inputs block"
}

@test "lint_ci_templates: flags a job body written as a flow mapping" {
  __f="$(fixture flow-job.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint": {extends: .base, before_script: [echo nope]}
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_failure
  assert_output --partial "defines before_script"
}

@test "lint_ci_templates: reports a before_script once, not once per line of it" {
  run lint_ci_templates "" "$REDEFINES"
  assert_failure
  # Count the anchored findings only; the rejection summary names the rule too.
  assert_equal "$(printf '%s\n' "$output" | grep -c 'redefines/template.yml:')" 1
}

# ==========================================================================
# lint_ci_templates -- before_script nested where it is not a job key
# ==========================================================================

@test "lint_ci_templates: an include's inputs may be named before_script" {
  __f="$(fixture include-input.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
include:
  - local: /templates/base/template.yml
    inputs:
      before_script: an input name is not a job key
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: a script entry mentioning before_script is not a finding" {
  __f="$(fixture script-entry.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint":
  script:
    - echo "before_script: quoted text"
    - before_script: a mapping under a script entry
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: a heredoc inside a block scalar is not a finding" {
  __f="$(fixture heredoc.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint":
  script:
    - |
      cat <<'EOF' > generated.yml
      before_script:
        - echo written into another file
      EOF
    - echo done
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: a plain scalar continued across lines is not a finding" {
  __f="$(fixture plain-scalar.yml <<'FIX'
spec:
  inputs:
    stage:
      default: linting
---
"ksoft/shell/lint":
  script:
    - cat <<EOF
      before_script: text continuing the scalar
      EOF
FIX
)"

  run lint_ci_templates "" "$__f"
  assert_success
}

@test "lint_ci_templates: the shipped member fixture carries every nested shape cleanly" {
  run lint_ci_templates "" "$MEMBER"
  assert_success
  assert_output ""
}

# ==========================================================================
# lint_ci_templates -- reporting
# ==========================================================================

@test "lint_ci_templates: reports every file, not just the first offender" {
  run lint_ci_templates "" "$NO_INPUTS" "$REDEFINES"
  assert_failure
  assert_output --partial "no-inputs/template.yml"
  assert_output --partial "redefines/template.yml"
}

@test "lint_ci_templates: skips a path that does not exist rather than failing on it" {
  run lint_ci_templates "" "$BATS_TEST_TMPDIR/absent.yml"
  assert_success
}

# ==========================================================================
# base-template matching
# ==========================================================================

@test "__lint__template_is_base: an empty base exempts nothing" {
  run __lint__template_is_base "" "templates/base/template.yml"
  assert_output "false"
}

@test "__lint__template_is_base: matches a base spelled the same way" {
  run __lint__template_is_base "templates/base/template.yml" "templates/base/template.yml"
  assert_output "true"
}

@test "__lint__template_is_base: matches across an absolute and a relative spelling" {
  PROJ="/repo" run __lint__template_is_base \
    "/repo/templates/base/template.yml" \
    "templates/base/template.yml"
  assert_output "true"
}

@test "__lint__template_is_base: matches across a ./-prefixed spelling" {
  run __lint__template_is_base "./templates/base/template.yml" "templates/base/template.yml"
  assert_output "true"
}

@test "__lint__template_is_base: a sibling template is not the base" {
  run __lint__template_is_base "templates/base/template.yml" "templates/member/template.yml"
  assert_output "false"
}

# ==========================================================================
# argument parsing
# ==========================================================================

@test "parse_args: collects file arguments and both flags" {
  parse_args --base b.yml --glob 'templates/*/template.yml' one.yml two.yml

  assert_equal "$BASE_TEMPLATE" "b.yml"
  assert_equal "$TEMPLATE_GLOB" "templates/*/template.yml"
  assert_equal "$(@len "$INPUT_FILES")" 2
  assert_equal "$(@get "$INPUT_FILES" '.[1]')" "two.yml"
}

@test "parse_args: keeps a path containing a space" {
  parse_args "my dir/template.yml"

  assert_equal "$(@len "$INPUT_FILES")" 1
  assert_equal "$(@get "$INPUT_FILES" '.[0]')" "my dir/template.yml"
}

@test "parse_args: rejects a flag given nothing to take" {
  run parse_args --base
  assert_failure
  assert_output --partial "Missing value for --base"
}

@test "parse_args: rejects an unknown option" {
  run parse_args --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
}

# ==========================================================================
# file selection
# ==========================================================================

@test "require_existing: passes when every named path exists" {
  run require_existing "$(@arr "$BASE" "$MEMBER")"
  assert_success
}

@test "require_existing: fails naming the paths that are missing" {
  run require_existing "$(@arr "$BASE" "$BATS_TEST_TMPDIR/absent.yml")"
  assert_failure
  assert_output --partial "No such template"
  assert_output --partial "absent.yml"
  refute_output --partial "base/template.yml"
}

@test "rel_matches: matches a path against a glob and rejects a sibling" {
  run rel_matches "templates/base/template.yml" 'templates/*/template.yml'
  assert_output "true"

  run rel_matches "templates/base/README.md" 'templates/*/template.yml'
  assert_output "false"
}

@test "discover_files: with no glob, discovers nothing" {
  TEMPLATE_GLOB=""
  run discover_files
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "discover_files: keeps the tracked paths matching the glob" {
  TEMPLATE_GLOB="test/fixtures/ci-template/*/template.yml"
  PROJ="$SHELLOPS_DIR" run discover_files
  assert_success
  assert_output --partial "/test/fixtures/ci-template/base/template.yml"
  refute_output --partial "/cli/ci-template-lint"
}

@test "discover_files: skips an untracked file the glob would otherwise match" {
  __repo="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$__repo/templates/tracked" "$__repo/templates/untracked"
  git -C "$__repo" init -q
  git -C "$__repo" config user.email t@example.com
  git -C "$__repo" config user.name tester
  printf 'spec:\n  inputs: {}\n' > "$__repo/templates/tracked/template.yml"
  printf 'spec:\n  inputs: {}\n' > "$__repo/templates/untracked/template.yml"
  git -C "$__repo" add templates/tracked/template.yml
  git -C "$__repo" commit -qm init

  TEMPLATE_GLOB="templates/*/template.yml"
  PROJ="$__repo" run discover_files
  assert_success
  assert_output --partial "templates/tracked/template.yml"
  refute_output --partial "untracked"
}

# ==========================================================================
# main
# ==========================================================================

@test "main: lints the catalog the glob selects" {
  PROJ="$SHELLOPS_DIR" run main \
    --base "test/fixtures/ci-template/base/template.yml" \
    --glob "test/fixtures/ci-template/*/template.yml"

  assert_failure
  assert_output --partial "no-inputs/template.yml"
  assert_output --partial "redefines/template.yml"
  refute_output --partial "member/template.yml"
}

@test "main: a named path that does not exist is an error, not an empty pass" {
  run main "$BATS_TEST_TMPDIR/absent.yml"
  assert_failure
  assert_output --partial "No such template"
}

@test "main: nothing to check is an error rather than a silent success" {
  run main --glob "templates/nowhere/*.yml"
  assert_failure
  assert_output --partial "No component templates to check."
}

@test "main: passes on a catalog of the base plus a clean member" {
  run main --base "$BASE" "$BASE" "$MEMBER"
  assert_success
}
