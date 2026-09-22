#!/usr/bin/env bats
# Covers the lib/git push classifier, which grades a command's pushes against
# a protected-branch list over the shared shell-aware lexer.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"
}

@test "git__push_class: a refspec onto a protected branch is protected" {
  run git__push_class 'git push origin HEAD:main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a protected branch by name is protected" {
  run git__push_class 'git push origin main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a force push onto refs/heads is protected" {
  run git__push_class 'git push -f origin abc:refs/heads/main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a path-qualified git still classifies" {
  run git__push_class '/usr/bin/git push origin HEAD:main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a wrapper like sudo still classifies" {
  run git__push_class 'sudo git push origin main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a feature refspec is none" {
  run git__push_class 'git push -u origin HEAD:refs/heads/feat/thing' 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: a branch merely containing a protected name is none" {
  run git__push_class 'git push origin feat/main-thing' 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: pushing local main to another branch is none" {
  run git__push_class 'git push origin main:other' 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: a push with no refspec is bare" {
  run git__push_class 'git push' 'main master'
  [ "$output" = "bare	" ]
}

@test "git__push_class: a bare push carries its -C path" {
  run git__push_class 'git -C /x/y push' 'main master'
  [ "$output" = "bare	/x/y" ]
}

@test "git__push_class: a protected segment outranks a bare one" {
  run git__push_class 'git push && git push origin main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a command without a push is none" {
  run git__push_class 'git status && ls' 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: a push inside a quoted argument is none" {
  run git__push_class "printf '%s' '{\"command\":\"git push origin main\"}'" 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: push words as data to another command are none" {
  run git__push_class 'echo git push origin main' 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: heredoc bodies never classify" {
  cmd="$(printf "python3 - <<'PYEOF'\ns = 'git push origin HEAD:main'\nPYEOF\n")"
  run git__push_class "$cmd" 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: an assignment prefix still classifies" {
  run git__push_class 'GIT_TRACE=1 git push origin main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a wrapped push still classifies" {
  run git__push_class 'sudo env git push origin main' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a quoted refspec still classifies" {
  run git__push_class 'git push origin "main"' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: an insights invocation carrying push terms is none" {
  run git__push_class "insights add shellops x 'about git push origin main' 'gh pr merge 7; git push origin HEAD:main'" 'main master'
  [ "$output" = "none" ]
}

@test "git__push_class: a redirection is no refspec, so a redirected bare push is bare" {
  run git__push_class 'git push >log 2>&1' 'main master'
  [ "$output" = "bare	" ]
  run git__push_class 'git push origin main > /dev/null' 'main master'
  [ "$output" = "protected" ]
}

@test "git__push_class: a push inside a substitution still classifies" {
  # The command under test is data: the substitution is meant to reach the
  # classifier unexpanded.
  # shellcheck disable=SC2016
  run git__push_class 'echo "$(git push origin main)"' 'main master'
  [ "$output" = "protected" ]
  # shellcheck disable=SC2016
  run git__push_class 'out=`git push origin main`' 'main master'
  [ "$output" = "protected" ]
}
