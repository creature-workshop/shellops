#!/bin/sh

import "$SHELLOPS_DIR/lib/git/api.sh"

: <<'MODULE'
Remotes beyond origin: naming one for a repository elsewhere, letting the
clone push to that host as a bot, pushing a tag to a remote, and publishing a
branch that carries one empty commit. A tag the remote already holds at the
same commit is a quiet success; at another commit it is a refusal.
MODULE

: <<'PUB_FUN'
Points the remote <name> at <url>, adding the remote when the clone has none
by that name and moving it when it has. Prints nothing.

Usage: git__remote_set <name> <url>
PUB_FUN
git__remote_set() {
  if git -C "$(__git__repo)" remote get-url "$1" >/dev/null 2>&1; then
    git -C "$(__git__repo)" remote set-url "$1" "$2"
    return
  fi

  git -C "$(__git__repo)" remote add "$1" "$2"
}

: <<'PUB_FUN'
Lets every request the clone makes to the server <url> carry HTTP basic
credentials for <user> with <token>, set on the repository's own config the
way a job authenticates as the bot: the token lives in a header and never in
a remote's URL, so no trace or listing of the remotes shows it.

  git__authorize_host https://gitlab.com oauth2 "$GITLAB_PROMOTION_TOKEN"

Usage: git__authorize_host <url> <user> <token>
PUB_FUN
git__authorize_host() {
  __git__authorize_host__credentials="$(printf '%s:%s' "$2" "$3" | base64 | tr -d '\n')"

  git -C "$(__git__repo)" config "http.${1}/.extraheader" "Authorization: Basic ${__git__authorize_host__credentials}"
}

: <<'PUB_FUN'
Pushes the tag <tag> this clone holds to <remote>. A tag the remote already
holds at the same commit is nothing to do and succeeds; one it holds at
another commit is refused, since a tag names one commit for good. Non-zero
when the push is refused.

Usage: git__push_tag <remote> <tag>
PUB_FUN
git__push_tag() {
  git -C "$(__git__repo)" push --quiet "$1" "refs/tags/${2}:refs/tags/${2}"
}

: <<'PUB_FUN'
Publishes <branch> on <remote> as one empty commit on top of <ref>, carrying
<message>, and prints the commit. The commit is written straight into the
object database, so the checkout keeps the branch, index and working tree it
had. Non-zero when the ref resolves to none or the remote refuses the push:
a branch the remote already holds elsewhere is refused, never forced.

Usage: git__publish_empty_commit origin origin/main promote/1.2.0-rc.1 "promote: 1.2.0-rc.1"
PUB_FUN
git__publish_empty_commit() {
  __git__publish_empty_commit__tip="$(git__commit_of "$2")" || return 1
  __git__publish_empty_commit__tree="$(git__tree_of "$2")" || return 1
  __git__publish_empty_commit__commit="$(git -C "$(__git__repo)" commit-tree \
    "$__git__publish_empty_commit__tree" \
    -p "$__git__publish_empty_commit__tip" \
    -m "$4"
  )" || return 1

  git -C "$(__git__repo)" push --quiet "$1" "${__git__publish_empty_commit__commit}:refs/heads/${3}" || return 1
  printf '%s\n' "$__git__publish_empty_commit__commit"
}
