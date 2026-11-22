#!/usr/bin/env bats

# The testing module never trusts its own selection: a change under the
# test-selection machinery resolves to a full_suite area, so dispatch runs
# every suite rather than a path-scoped (and possibly wrong) selection. An area
# whose code the other modules source earns the tag for the same reason -- its
# blast radius is every suite that loads it, not the suites named against it.
# These assertions run against shellops's OWN testmap.json and pin the policy
# in both directions: flipping a tagged area back to full_suite:false fails
# here, and so does re-tagging an area whose blast radius its own and
# multi-mapped consumer suites already cover.

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/areas/api.sh" \
    "$SHELLOPS_DIR/lib/testing/resolver.sh"

  # Resolve against the real repo config, not the test/ tree.
  export PROJ="$SHELLOPS_DIR"
  AREAS="$(areas__compute_areas "$(areas__load_areas_config)")"
}

# Asserts a changed path resolves to the named area and that area is full_suite.
assert_full_suite_path() {
  local path="$1" expected="$2"

  @arr __assert_full_suite_path__list "$path"
  assert_equal "$(text_at "$(testing__areas_for_paths "$AREAS" "$__assert_full_suite_path__list")" '.[0]')" "$expected"
  assert_equal "$(text_at "$AREAS" ".\"$expected\".full_suite")" "true"
}

@test "full_suite: a change under lib/testing runs the full suite" {
  assert_full_suite_path "lib/testing/dispatch.sh" "lib.testing"
}

@test "full_suite: a change under lib/labels runs the full suite" {
  assert_full_suite_path "lib/labels/apply.sh" "lib.labels"
}


# The root lib modules (import machinery, shared function files) load into
# every entrypoint.
@test "full_suite: a change to a root lib module runs the full suite" {
  assert_full_suite_path "lib/import.api.sh" "lib"
}

@test "full_suite: a change under .gitlab-ci/ runs the full suite" {
  assert_full_suite_path ".gitlab-ci/jobs/testing--impacted.yml" "testing-infra.ci.jobs"
  assert_full_suite_path ".gitlab-ci/sites/internal.yml" "testing-infra.ci.sites"
}

@test "full_suite: a change to .gitlab-ci.yml runs the full suite" {
  assert_full_suite_path ".gitlab-ci.yml" "testing-infra.pipeline"
}

# Every test loads .envrc, and .envrc reads the lock for the git trees it
# pins, so a change to the lock can break any test.
@test "full_suite: a change to .ops/lock runs the full suite" {
  assert_full_suite_path ".ops/lock" "repo.lock"
}

# Asserts a changed path resolves to the named area and that area is
# path-scoped: its own suites (plus the consumer suites multi-mapped into it)
# cover the blast radius, so it does not pay full-suite cost.
assert_path_scoped() {
  local path="$1" expected="$2"

  @arr __assert_path_scoped__list "$path"
  assert_equal "$(text_at "$(testing__areas_for_paths "$AREAS" "$__assert_path_scoped__list")" '.[0]')" "$expected"
  assert_equal "$(text_at "$AREAS" ".\"$expected\".full_suite")" "false"
}

@test "full_suite: a non-infra lib area stays path-scoped" {
  assert_path_scoped "lib/http/api.sh" "lib.http"
}

# The modules nearly everything loads stay path-scoped too: the resolver
# attaches every importer's tests over the import graph, so a change here
# selects its dependents' suites by that closure rather than by the tag. The
# selector itself runs on git and structs; while the full suite still runs
# beside the selection, the escape check is what polices that.
@test "full_suite: lib/git stays path-scoped, its dependents reached through the import graph" {
  assert_path_scoped "lib/git/api.sh" "lib.git"
}

@test "full_suite: lib/structs stays path-scoped, its dependents reached through the import graph" {
  assert_path_scoped "lib/structs/api.sh" "lib.structs"
}

@test "full_suite: lib/violet stays path-scoped" {
  assert_path_scoped "lib/violet/api.sh" "lib.violet"
}

@test "full_suite: lib/shell_rc stays path-scoped" {
  assert_path_scoped "lib/shell_rc/api.sh" "lib.shell_rc"
}

# lib/fingerprint's consumers call it once at import to declare inputs, and two
# of them (labels/apply, testing/dispatch) run in every MR pipeline regardless
# of selection, so a break there fails those jobs loudly; report content is
# covered by the area's own suites.
@test "full_suite: lib/fingerprint stays path-scoped" {
  assert_path_scoped "lib/fingerprint/api.sh" "lib.fingerprint"
}

# The forge facade and its adaptors fail loudly in the jobs that drive them;
# their areas carry the direct consumer suites instead of the tag.
@test "full_suite: lib/forge stays path-scoped" {
  assert_path_scoped "lib/forge/api.sh" "lib.forge"
}

@test "full_suite: lib/forgejo stays path-scoped" {
  assert_path_scoped "lib/forgejo/api.sh" "lib.forgejo"
}

@test "full_suite: lib/markdown stays path-scoped" {
  assert_path_scoped "lib/markdown/api.sh" "lib.markdown"
}
