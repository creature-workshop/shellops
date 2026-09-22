#!/usr/bin/env bats
# Covers git__command_invocations, which reads the git invocations a shell
# command runs -- dir, verb, and arguments -- over the shared shell-aware
# lexer.
#
# The commands under test are data: a `$( )` or backtick spelled inside single
# quotes is meant to reach the reader unexpanded.
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"
}

# The struct a verb printed, compacted, so a case can compare it whole.
compact() {
  jq -c . <<< "$1"
}

@test "git__command_invocations: reads dir, verb, and args past git's own flags" {
  run git__command_invocations 'git -C /r -c x=y pull --ff-only origin main'
  assert_success
  [ "$(compact "$output")" = '[{"dir":"/r","verb":"pull","args":["--ff-only","origin","main"]}]' ]
}

@test "git__command_invocations: one invocation per simple command, in command order" {
  run git__command_invocations 'cd x && git status; make || git -C sub commit -m "a b"'
  [ "$(compact "$output")" = '[{"dir":"","verb":"status","args":[]},{"dir":"sub","verb":"commit","args":["-m","a b"]}]' ]
}

@test "git__command_invocations: opens \$( ), backtick, process, and double-quoted substitutions" {
  run git__command_invocations 'echo "$(git log -1)" `git status` <(git diff) $(git add .)'
  [ "$(compact "$output")" = '[{"dir":"","verb":"log","args":["-1"]},{"dir":"","verb":"status","args":[]},{"dir":"","verb":"diff","args":[]},{"dir":"","verb":"add","args":["."]}]' ]
}

@test "git__command_invocations: redirections are no part of the invocation" {
  run git__command_invocations 'git pull --ff-only 2>&1 >log < in |& tee x ; git commit > out 2> err'
  [ "$(compact "$output")" = '[{"dir":"","verb":"pull","args":["--ff-only"]},{"dir":"","verb":"commit","args":[]}]' ]
}

@test "git__command_invocations: a wrapper or assignment before git still reads" {
  run git__command_invocations 'GIT_TRACE=1 sudo env /usr/bin/git add .'
  [ "$(compact "$output")" = '[{"dir":"","verb":"add","args":["."]}]' ]
}

@test "git__command_invocations: git as data, quoted or in a heredoc, is no invocation" {
  run git__command_invocations "printf '%s' 'git commit && x' \"git rm y\" && echo git commit"
  [ "$(compact "$output")" = '[]' ]
  cmd="$(printf "cat <<'EOF'\ngit commit -am x\nEOF\n")"
  run git__command_invocations "$cmd"
  [ "$(compact "$output")" = '[]' ]
}

@test "git__command_invocations: a heredoc opened with the operator glued to its command is data too" {
  cmd="$(printf ":<<'DOC'\ngit commit -am x\nDOC\ngit status\n")"
  run git__command_invocations "$cmd"
  [ "$(compact "$output")" = '[{"dir":"","verb":"status","args":[]}]' ]
}

@test "git__command_invocations: a bare git has an empty verb; a command without git reads as none" {
  run git__command_invocations 'git -C /r'
  [ "$(compact "$output")" = '[{"dir":"/r","verb":"","args":[]}]' ]
  run git__command_invocations 'ls -la'
  assert_success
  [ "$(compact "$output")" = '[]' ]
}
