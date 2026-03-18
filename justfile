
set shell := ["bash", "-c", "unset __ENVRC_LOADED; . ./.envrc && $1", "-"]

bats_bin := "test/lib/bats-core/bin/bats"
test_dir := "test"

# Run all project tests (excludes bats' own test suite)
test *filter:
  {{bats_bin}} {{if filter == "" { test_dir } else { "" } }} \
    {{ if filter != "" { test_dir + "/" + filter + ".bats" } else { "" } }}

# Lint all shell scripts with shellcheck
lint:
  shellcheck lib/*.sh cli/* actions/**/*

# Run shellcheck on a single file
check file:
  shellcheck {{file}}

# Bump the version tag
bump *args:
  cli/git-bump {{args}}

# Publish a release
publish *args:
  cli/publish-release {{args}}
