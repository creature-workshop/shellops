#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # each case sets PROJ for itself
# lib/self/pins: the git entries of a lock read off its fixed shape with no
# JSON reader; the lock the shell runs on, PROJ's when it names a git
# dependency and shellops' own otherwise; and self__pins__ensure fetching
# every tree the lock names, linking the ones a dependency pins, writing
# the pins file with one exported variable per repository, sourcing it,
# fetching nothing on a second shell, and fetching again a tree the cache
# lost. A dependency the lock names twice, as a tool and through strata,
# keeps both trees, the tool's takes the variable and the other is a
# mounted line the boot checks, and a tree the lock stops naming goes. A
# tree whose entry names a symlink with no parent, an import or a tool of
# the git channel, gets a record in self__pins__SYMLINKS, which
# self__symlinks__ensure links at that path of the host. A tree that
# shellops declares for the host gets none, and a lock that records the
# path under mount is read the same way. A
# host that names a git dependency of its own still boots on the trees
# shellops' lock names, and self__pins__own reads the tree shellops' own
# lock names whatever the host pins. A dependency's repository resolves beside the one
# that named it, or from <NAME>_URL, and its variable is its name in upper
# case with _DIR after it. The pins file records each tree relative to its
# own directory, so a copy of a host with its cache, in a directory that is
# no git repository, boots with no forge and writes nothing, and a
# repository is resolved only for a tree that is absent.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/fixtures.sh"
  import "$SHELLOPS_DIR/lib/self/dependencies/api.sh"
  import "$SHELLOPS_DIR/lib/self/lock/api.sh"
  import "$SHELLOPS_DIR/lib/self/symlinks.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  STRATA="$(git__trees__fixture_strata_forge "$FORGE")"
  LOGS="$(git -C "$FORGE/shell-logs.git" rev-parse main)"
  HOST="$BATS_TEST_TMPDIR/host"
  git__trees__fixture_host "$HOST" "$FORGE"
  CACHE="$HOST/.ops/cache"
  unset STRATA_URL SHELL_LOGS_URL
  export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
}

# The names of the entries under the cache directory $1, one per line.
entries_under() {
  find "$1" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort
}

# A copy of the host's lock and cache at $1, a directory that is no git
# repository, after which the host and the forge are gone.
copy_host_without_git() {
  mkdir -p "$1"
  cp -a "$HOST/.ops" "$1/.ops"
  rm -rf "$HOST" "$FORGE"
}

# The lock of a host that pins strata, and shell-logs through it.
write_host_lock() {
  @obj __write_host_lock__strata '.commit' "$STRATA"
  @obj __write_host_lock__shell_logs '.commit' "$LOGS" '.repository' ../shell-logs.git '.via' strata '.symlink' shell/.logs
  @obj __write_host_lock__first \
    '.strata' "$__write_host_lock__strata" \
    '."shell-logs"' "$__write_host_lock__shell_logs"
  self__dependencies__set_imports "$__write_host_lock__first" "$HOST"
}

@test "self__pins__entries: one line per tree of the lock, its fields in order and the ones it lacks empty, and nothing for a lock with none or no lock" {
  write_host_lock
  run self__pins__entries "$HOST/.ops/lock"
  assert_success
  assert_line --index 0 "strata|$STRATA|||"
  assert_line --index 1 "shell-logs|$LOGS|../shell-logs.git|strata|shell/.logs"

  self__lock__set_seeds 1 2 "$BATS_TEST_TMPDIR/other"
  run self__pins__entries "$BATS_TEST_TMPDIR/other/.ops/lock"
  assert_output ""
  run self__pins__entries "$BATS_TEST_TMPDIR/none/.ops/lock"
  assert_success
  assert_output ""
}

@test "self__pins__entries: the git channel's trees come before the imports, and a lock written before the imports map existed reads the same way" {
  @obj tool '.version' abc123 '.repository' ../tool.git
  @obj git '.tool' "$tool"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$BATS_TEST_TMPDIR/both"
  @obj strata '.commit' "$STRATA"
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$BATS_TEST_TMPDIR/both"
  run self__pins__entries "$BATS_TEST_TMPDIR/both/.ops/lock"
  assert_success
  assert_line --index 0 "tool|abc123|../tool.git||"
  assert_line --index 1 "strata|$STRATA|||"

  @obj git_strata '.commit' "$STRATA" '.scope' run-time
  @obj tool '.commit' abc123 '.scope' dev-time '.repository' ../tool.git
  @obj git \
    '.strata' "$git_strata" \
    '.tool' "$tool"
  @obj first '.git' "$git"
  self__lock__set_section dependencies "$first" "$BATS_TEST_TMPDIR/before"
  run self__pins__entries "$BATS_TEST_TMPDIR/before/.ops/lock"
  assert_success
  assert_line --index 0 "strata|$STRATA|||"
  assert_line --index 1 "tool|abc123|../tool.git||"
}

# The lock of a host that pins strata and links it at the path $1.
write_host_lock_linking_strata() {
  @obj __write_host_lock_linking_strata__strata '.commit' "$STRATA" '.symlink' "$1"
  @obj __write_host_lock_linking_strata__imports '.strata' "$__write_host_lock_linking_strata__strata"
  self__dependencies__set_imports "$__write_host_lock_linking_strata__imports" "$HOST"
}

@test "self__pins__root: PROJ when its lock names a git dependency, and shellops' checkout otherwise" {
  export PROJ="$HOST"
  self__pins__root
  assert_equal "$__self__pins__root__dir" "$SHELLOPS_DIR"

  write_host_lock
  self__pins__root
  assert_equal "$__self__pins__root__dir" "$HOST"
}

@test "self__pins__ensure: fetches every tree the lock names beside the host's origin, links the one strata pins, writes the pins file and exports a variable per repository" {
  export PROJ="$HOST"
  write_host_lock

  self__pins__ensure

  assert_equal "$STRATA_DIR" "$CACHE/strata/$STRATA"
  assert_equal "$SHELL_LOGS_DIR" "$CACHE/shell-logs/$LOGS"
  assert [ -f "$STRATA_DIR/shell/silt/api.sh" ]
  assert [ -f "$STRATA_DIR/shell/.logs/shell/log/api.sh" ]
  assert_equal "$(readlink "$STRATA_DIR/shell/.logs")" "../../../shell-logs/$LOGS"
  run cat "$CACHE/pins.sh"
  assert_line "export STRATA_DIR=\"\$__self__pins__TREES/strata/$STRATA\""
  assert_line "export SHELL_LOGS_DIR=\"\$__self__pins__TREES/shell-logs/$LOGS\""
}

@test "self__pins__ensure: records a tree the lock links with no parent in self__pins__SYMLINKS, and self__symlinks__ensure links it at that path of the host" {
  export PROJ="$HOST"
  write_host_lock_linking_strata vendor/strata

  self__pins__ensure

  assert_equal "$STRATA_DIR" "$CACHE/strata/$STRATA"
  assert_equal "$self__pins__SYMLINKS" "$HOST|vendor/strata|$CACHE/strata/$STRATA
"
  self__symlinks__ensure "$self__pins__SYMLINKS"
  assert_equal "$(readlink "$HOST/vendor/strata")" "../.ops/cache/strata/$STRATA"
  assert [ -f "$HOST/vendor/strata/shell/silt/api.sh" ]
}

@test "self__pins__ensure: a second shell records the same link once and rewrites nothing, and self__symlinks__ensure makes a link again when it was removed" {
  export PROJ="$HOST"
  write_host_lock_linking_strata vendor/strata
  self__pins__ensure
  self__symlinks__ensure "$self__pins__SYMLINKS"
  __written="$(stat -c %Y.%i "$CACHE/pins.sh")"
  rm "$HOST/vendor/strata"

  self__pins__ensure
  self__symlinks__ensure "$self__pins__SYMLINKS"

  assert_equal "$(stat -c %Y.%i "$CACHE/pins.sh")" "$__written"
  assert_equal "$self__pins__SYMLINKS" "$HOST|vendor/strata|$CACHE/strata/$STRATA
"
  assert_equal "$(readlink "$HOST/vendor/strata")" "../.ops/cache/strata/$STRATA"
}

@test "self__pins__ensure: records a tool of the git channel at the path its entry names, as it records an import" {
  export PROJ="$HOST"
  @obj shell_logs '.version' "$LOGS" '.symlink' vendor/logs
  @obj git '."shell-logs"' "$shell_logs"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"

  self__pins__ensure
  self__symlinks__ensure "$self__pins__SYMLINKS"

  assert_equal "$(readlink "$HOST/vendor/logs")" "../.ops/cache/shell-logs/$LOGS"
  assert [ -f "$HOST/vendor/logs/shell/log/api.sh" ]
}

@test "self__pins__ensure: a tree that shellops declares for the host is fetched and gets no record in self__pins__SYMLINKS" {
  export PROJ="$HOST"
  export SHELL_LOGS_URL="$FORGE/shell-logs.git"
  @obj shell_logs '.version' "$LOGS" '.via' "$self__pins__SHELLOPS" '.symlink' vendor/logs
  @obj git '."shell-logs"' "$shell_logs"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"

  self__pins__ensure

  assert_equal "$SHELL_LOGS_DIR" "$CACHE/shell-logs/$LOGS"
  assert_equal "$self__pins__SYMLINKS" ""
}

@test "self__pins__ensure: a lock that records the path under mount links the tree as one that records it under symlink" {
  export PROJ="$HOST"
  @obj strata '.commit' "$STRATA"
  @obj shell_logs '.commit' "$LOGS" '.via' strata '.mount' shell/.logs
  @obj imports '.strata' "$strata" '."shell-logs"' "$shell_logs"
  self__dependencies__set_imports "$imports" "$HOST"

  self__pins__ensure

  assert_equal "$(readlink "$CACHE/strata/$STRATA/shell/.logs")" "../../../shell-logs/$LOGS"
}

@test "self__pins__ensure: boots a cold cache for a caller with IFS unset under set -u" {
  export PROJ="$HOST"
  write_host_lock

  run bash -uc 'unset IFS; source "$SHELLOPS_DIR/.envrc"; cat "$PROJ/.ops/cache/pins.sh"; printf "%s\n" "$STRATA_DIR"'
  assert_success
  assert_line "export STRATA_DIR=\"\$__self__pins__TREES/strata/$STRATA\""
  assert_line "export SHELL_LOGS_DIR=\"\$__self__pins__TREES/shell-logs/$LOGS\""
  assert_line "$CACHE/strata/$STRATA"
}

@test "self__pins__ensure: a second shell fetches nothing and rewrites nothing, and a tree the cache lost is fetched again" {
  export PROJ="$HOST"
  write_host_lock
  self__pins__ensure
  touch -t 200001010000 "$HOST/.ops/lock"
  touch "$CACHE/strata/$STRATA/marker"

  rm -rf "$FORGE"
  run self__pins__ensure
  assert_success
  assert_output ""
  assert [ -f "$CACHE/strata/$STRATA/marker" ]
  assert [ ! "$CACHE/pins.sh" -nt "$CACHE/strata/$STRATA/marker" ]

  rm -rf "$CACHE/shell-logs"
  run self__pins__ensure
  assert_failure
  assert_output --partial "shell-logs at $LOGS could not be fetched from $FORGE/shell-logs.git"
}

@test "self__pins__ensure: a copy of the host with its cache, in a directory that is no git repository, boots on the pins file it has with no forge and no <NAME>_URL, and rewrites nothing" {
  export PROJ="$HOST"
  write_host_lock
  self__pins__ensure
  __copy="$BATS_TEST_TMPDIR/copy"
  copy_host_without_git "$__copy"
  touch "$__copy/marker"

  export PROJ="$__copy"
  self__pins__ensure

  assert_equal "$STRATA_DIR" "$__copy/.ops/cache/strata/$STRATA"
  assert_equal "$SHELL_LOGS_DIR" "$__copy/.ops/cache/shell-logs/$LOGS"
  assert [ -f "$STRATA_DIR/shell/.logs/shell/log/api.sh" ]
  assert [ ! "$__copy/.ops/cache/pins.sh" -nt "$__copy/marker" ]
  run self__pins__trees "$__copy/.ops/cache/pins.sh"
  assert_line --index 0 "$__copy/.ops/cache/strata/$STRATA"
  assert_line --index 1 "$__copy/.ops/cache/shell-logs/$LOGS"
}

@test "self__pins__ensure: a stale pins file is written again with no origin when every tree is present, and a tree that is absent fails, naming the directory that has no origin" {
  export PROJ="$HOST"
  write_host_lock
  self__pins__ensure
  __copy="$BATS_TEST_TMPDIR/copy"
  copy_host_without_git "$__copy"
  touch -t 200001010000 "$__copy/.ops/cache/pins.sh"

  export PROJ="$__copy"
  self__pins__ensure

  assert_equal "$STRATA_DIR" "$__copy/.ops/cache/strata/$STRATA"
  assert_equal "$SHELL_LOGS_DIR" "$__copy/.ops/cache/shell-logs/$LOGS"
  assert [ "$__copy/.ops/cache/pins.sh" -nt "$__copy/.ops/lock" ]

  rm -rf "$__copy/.ops/cache/shell-logs"
  run self__pins__ensure
  assert_failure
  assert_output --partial "$__copy has no origin to find its dependencies beside"
}

@test "self__pins__ensure: a dependency the lock names twice, as a tool and through strata, keeps both trees, the tool's takes the variable and the other is a mounted line a boot checks, a second shell rewrites nothing, and the tree of a pin the lock drops goes" {
  export PROJ="$HOST"
  __later="$(git__trees__fixture_later "$FORGE/shell-logs.git" shell/log/later.sh '# a later logger')"
  @obj shell_logs '.version' "$__later" '.repository' ../shell-logs.git
  @obj git '."shell-logs"' "$shell_logs"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"
  write_host_lock

  self__pins__ensure
  assert [ -f "$CACHE/shell-logs/$LOGS/shell/log/api.sh" ]
  assert [ -f "$CACHE/shell-logs/$__later/shell/log/later.sh" ]
  assert_equal "$(readlink "$CACHE/strata/$STRATA/shell/.logs")" "../../../shell-logs/$LOGS"
  assert_equal "$SHELL_LOGS_DIR" "$CACHE/shell-logs/$__later"
  run cat "$CACHE/pins.sh"
  assert_line "# mounted: \$__self__pins__TREES/shell-logs/$LOGS"
  refute_line "export SHELL_LOGS_DIR=\"\$__self__pins__TREES/shell-logs/$LOGS\""
  assert_equal "$(self__pins__trees "$CACHE/pins.sh" | grep -c '/shell-logs/')" 2

  touch -t 200001010000 "$HOST/.ops/lock"
  touch "$CACHE/strata/$STRATA/marker"
  run self__pins__ensure
  assert_success
  assert_output ""
  assert [ ! "$CACHE/pins.sh" -nt "$CACHE/strata/$STRATA/marker" ]

  rm -rf "$CACHE/shell-logs/$LOGS"
  self__pins__ensure
  assert [ -f "$CACHE/shell-logs/$LOGS/shell/log/api.sh" ]

  @obj no_git
  @obj git '.git' "$no_git"
  self__dependencies__set_tools "$git" "$HOST"
  self__pins__ensure
  assert [ -d "$CACHE/shell-logs/$LOGS" ]
  assert [ ! -d "$CACHE/shell-logs/$__later" ]
}

@test "self__pins__ensure: a lock that changed is read again" {
  export PROJ="$HOST"
  write_host_lock
  self__pins__ensure
  mkdir -p "$FORGE/again"
  __second="$(git__trees__fixture_strata_forge "$FORGE/again" 'a second strata')"
  assert [ "$__second" != "$STRATA" ]
  sleep 1
  @obj strata '.commit' "$__second" '.repository' "$FORGE/again/strata.git"
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$HOST"

  self__pins__ensure

  assert_equal "$STRATA_DIR" "$CACHE/strata/$__second"
  assert_equal "$(entries_under "$CACHE/strata" | tr '\n' ' ')" "$__second $__second.gitlinks "
}

@test "self__pins__ensure: with no lock anywhere it does nothing, and a host whose lock names no git dependency runs on shellops' own" {
  export PROJ="$HOST"
  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  mkdir -p "$SHELLOPS_DIR"
  run self__pins__ensure
  assert_success
  assert_output ""

  git__trees__fixture_identity "$SHELLOPS_DIR" 2>/dev/null || true
  git init -q -b main "$SHELLOPS_DIR"
  git -C "$SHELLOPS_DIR" remote add origin "$FORGE/shellops.git"
  @obj strata '.commit' "$STRATA"
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$SHELLOPS_DIR"
  self__lock__set_seeds 1 2 "$HOST"

  self__pins__ensure

  assert_equal "$STRATA_DIR" "$SHELLOPS_DIR/.ops/cache/strata/$STRATA"
  assert [ -f "$STRATA_DIR/shell/silt/api.sh" ]
}

@test "self__pins__ensure: a host whose lock names a dev-time tree of its own still runs on the strata shellops' lock names, each from its own cache" {
  export PROJ="$HOST"
  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  git__trees__fixture_identity "$SHELLOPS_DIR" 2>/dev/null || true
  git init -q -b main "$SHELLOPS_DIR"
  git -C "$SHELLOPS_DIR" remote add origin "$FORGE/shellops.git"
  @obj strata '.commit' "$STRATA"
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$SHELLOPS_DIR"
  @obj shell_logs '.version' "$LOGS" '.repository' ../shell-logs.git
  @obj git '."shell-logs"' "$shell_logs"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"

  self__pins__ensure

  assert_equal "$STRATA_DIR" "$SHELLOPS_DIR/.ops/cache/strata/$STRATA"
  assert_equal "$SHELL_LOGS_DIR" "$CACHE/shell-logs/$LOGS"
  assert [ -f "$STRATA_DIR/shell/silt/api.sh" ]
  assert [ -f "$SHELL_LOGS_DIR/shell/log/api.sh" ]
  run cat "$CACHE/pins.sh"
  refute_line --partial "STRATA_DIR"
  run cat "$SHELLOPS_DIR/.ops/cache/pins.sh"
  assert_line "export STRATA_DIR=\"\$__self__pins__TREES/strata/$STRATA\""
}

@test "self__pins__own: the tree shellops' own lock names for a dependency, whatever the host's lock names under the same name, and nothing for one it does not name" {
  export PROJ="$HOST"
  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  git__trees__fixture_identity "$SHELLOPS_DIR" 2>/dev/null || true
  git init -q -b main "$SHELLOPS_DIR"
  git -C "$SHELLOPS_DIR" remote add origin "$FORGE/shellops.git"
  @obj strata '.commit' "$STRATA"
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$SHELLOPS_DIR"
  @obj git_strata '.version' "$STRATA" '.repository' ../strata.git
  @obj git '.strata' "$git_strata"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"

  self__pins__ensure
  assert_equal "$STRATA_DIR" "$CACHE/strata/$STRATA"

  self__pins__own strata
  assert_equal "$__self__pins__own__dir" "$SHELLOPS_DIR/.ops/cache/strata/$STRATA"

  self__pins__own shell-lint
  assert_equal "$__self__pins__own__dir" ""
}

@test "self__pins__url: a tree shellops declares resolves as shellops' own checkout resolves it, beside shellops' origin wherever the host is, unless the lock pins a dependency named shellops" {
  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  git init -q -b main "$SHELLOPS_DIR"
  git -C "$SHELLOPS_DIR" remote add origin https://forge/ksoft/shellops.git
  git -C "$HOST" remote set-url origin https://forge/ksoft/operations/host.git

  self__pins__forget
  assert_equal "$(self__pins__url "$HOST" shell-docs '' shellops)" "https://forge/ksoft/shell-docs.git"
  assert_equal "$(self__pins__url "$HOST" shell-docs ../libraries/shell-docs.git shellops)" "https://forge/ksoft/libraries/shell-docs.git"
  assert_equal "$(SHELL_DOCS_URL=/elsewhere/shell-docs.git self__pins__url "$HOST" shell-docs '' shellops)" "/elsewhere/shell-docs.git"

  self__pins__remember shellops 57bc https://forge/ksoft/operations/shellops.git ''
  assert_equal "$(self__pins__url "$HOST" shell-docs '' shellops)" "https://forge/ksoft/operations/shell-docs.git"
}

@test "self__pins__ensure: a host in another group than shellops fetches the tool trees shellops declares from beside shellops' origin" {
  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  git init -q -b main "$SHELLOPS_DIR"
  git -C "$SHELLOPS_DIR" remote add origin "$FORGE/shellops.git"
  git -C "$HOST" remote set-url origin "$FORGE/operations/host.git"
  export PROJ="$HOST"
  @obj shell_logs '.version' "$LOGS" '.via' shellops
  @obj git '."shell-logs"' "$shell_logs"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"

  self__pins__ensure

  assert_equal "$SHELL_LOGS_DIR" "$CACHE/shell-logs/$LOGS"
  assert [ -f "$SHELL_LOGS_DIR/shell/log/api.sh" ]
}

@test "self__pins__url: <NAME>_URL wins, an absolute repository needs no origin, a dependency reached through a parent is beside the parent's whatever it declared, and one with no repository is beside the host's origin, as is one reached through a parent that names none" {
  assert_equal "$(self__pins__url "$HOST" strata '' '')" "$FORGE/strata.git"
  assert_equal "$(STRATA_URL=/elsewhere/strata.git self__pins__url "$HOST" strata '' '')" "/elsewhere/strata.git"

  self__pins__forget
  self__pins__remember strata "$STRATA" "https://forge/ksoft/strata.git" ''
  assert_equal "$(self__pins__url "$HOST" shell-logs ../shell-logs.git strata)" "https://forge/ksoft/shell-logs.git"
  assert_equal "$(self__pins__url "$HOST" shell-goldens https://forge/ksoft/libraries/shell-goldens.git strata)" "https://forge/ksoft/shell-goldens.git"
  assert_equal "$(self__pins__url "$HOST" shell-goldens '' strata)" "https://forge/ksoft/shell-goldens.git"

  run self__pins__url "$BATS_TEST_TMPDIR/noorigin" tool '' ''
  assert_failure
  assert_output --partial "has no origin"
  assert_equal "$(self__pins__url "$BATS_TEST_TMPDIR/noorigin" tool https://forge/libraries/tool.git '')" "https://forge/libraries/tool.git"

  self__pins__forget
  self__pins__remember strata "$STRATA" '' ''
  assert_equal "$(self__pins__url "$HOST" shell-logs ../shell-logs.git strata)" "$FORGE/shell-logs.git"
  run self__pins__url "$BATS_TEST_TMPDIR/noorigin" shell-logs ../shell-logs.git strata
  assert_failure
  assert_output --partial "has no origin"
}

@test "__self__pins__located: a tree recorded relative to the pins file is under the file's directory, and one recorded as an absolute path is as recorded" {
  __self__pins__located /p/.ops/cache "\$__self__pins__TREES/strata/73e6"
  assert_equal "$__self__pins__located__dir" "/p/.ops/cache/strata/73e6"

  __self__pins__located /p/.ops/cache /q/.ops/cache/strata/73e6
  assert_equal "$__self__pins__located__dir" "/q/.ops/cache/strata/73e6"
}

@test "self__pins__trees and self__pins__command: the trees a pins file names in order, and the executable cli/<name> of the first tree the pins name, the host's before shellops', and nothing when none carries one" {
  export PROJ="$HOST"
  TOOL="$(self__fixture_command_forge "$FORGE/tool.git" docs)"
  @obj tool '.version' "$TOOL" '.repository' ../tool.git
  @obj git '.tool' "$tool"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"
  self__pins__ensure

  run self__pins__trees "$CACHE/pins.sh"
  assert_success
  assert_output "$CACHE/tool/$TOOL"
  assert_equal "$(self__pins__command docs)" "$CACHE/tool/$TOOL/cli/docs"
  assert_equal "$(self__pins__command lint)" "$SHELL_LINT_DIR/cli/lint"
  assert_equal "$(self__pins__command nope)" ""
}

@test "self__pins__commands: each command once with the dependency that carries it, the host's trees before shellops'" {
  export PROJ="$HOST"
  TOOL="$(self__fixture_command_forge "$FORGE/tool.git" docs)"
  @obj tool '.version' "$TOOL" '.repository' ../tool.git
  @obj git '.tool' "$tool"
  @obj first '.git' "$git"
  self__dependencies__set_tools "$first" "$HOST"
  self__pins__ensure

  run self__pins__commands
  assert_success
  assert_line --index 0 "docs tool"
  assert_line "lint shell-lint"
  refute_line "docs shell-docs"
}

@test "__self__pins__variable: the dependency's name in upper case with a low line for each dash, and _DIR after it" {
  assert_equal "$(__self__pins__variable strata)" "STRATA_DIR"
  assert_equal "$(__self__pins__variable shell-logs)" "SHELL_LOGS_DIR"
}
