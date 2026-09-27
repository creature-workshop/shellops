#!/bin/sh

: <<'FRAGMENT'
The on-disk shapes a test of lib/self needs standing up: what the forge
holds for strata, as far as shellops reads it. They sit beside the module
and outside its api, so loading lib/self hands production code no fixture.

Nothing here knows what runs it: paths are given, not read out of a harness
variable.
FRAGMENT

: <<'PUB_FUN'
Builds two bare repositories under <dir>, standing in for the forge:
<dir>/shell-logs.git, holding a logger, and <dir>/strata.git, holding a
SILT library at shell/silt/api.sh that defines silt__fixture_answer, with
shell-logs pinned at shell/.logs the way a submodule pins it. Prints the
strata commit.

Usage: self__fixture_strata_forge "$BATS_TEST_TMPDIR/forge"  ->  4f1c...
PUB_FUN
self__fixture_strata_forge() {
  __self__fixture_strata_forge__logs="$(__self__fixture_published "$1/shell-logs.git" shell/log/api.sh '# the logger')"

  git init -q -b main "$1/strata.seed"
  __self__fixture_identity "$1/strata.seed"
  mkdir -p "$1/strata.seed/shell/silt"
  printf 'silt__fixture_answer() {\n  printf "silt\\n"\n}\n' > "$1/strata.seed/shell/silt/api.sh"
  git -C "$1/strata.seed" add -A
  git -C "$1/strata.seed" update-index --add --cacheinfo "160000,$__self__fixture_strata_forge__logs,shell/.logs"
  git -C "$1/strata.seed" commit -q -m strata

  git init -q --bare -b main "$1/strata.git"
  git -C "$1/strata.seed" push -q "$1/strata.git" main
  git -C "$1/strata.seed" rev-parse HEAD
  rm -rf "$1/strata.seed"
}

: <<'FUN'
Builds a bare repository at <remote> whose main holds one commit with one
file, <path> holding <text>, and prints the commit.

Usage: __self__fixture_published <remote> <path> <text>
FUN
__self__fixture_published() {
  git init -q -b main "$1.seed"
  __self__fixture_identity "$1.seed"
  mkdir -p "$(dirname "$1.seed/$2")"
  printf '%s\n' "$3" > "$1.seed/$2"
  git -C "$1.seed" add -A
  git -C "$1.seed" commit -q -m seed

  git init -q --bare -b main "$1"
  git -C "$1.seed" push -q "$1" main
  git -C "$1.seed" rev-parse HEAD
  rm -rf "$1.seed"
}

: <<'FUN'
Gives the repository at <dir> a test identity and no signing, so a commit
needs no key and names no person.

Usage: __self__fixture_identity <dir>
FUN
__self__fixture_identity() {
  git -C "$1" config user.name test
  git -C "$1" config user.email test@example.com
  git -C "$1" config commit.gpgSign false
}
