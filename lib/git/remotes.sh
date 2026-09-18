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

Usage: git_remote_set <name> <url>
PUB_FUN
git_remote_set() {
  if git -C "$(__git_api__repo)" remote get-url "$1" >/dev/null 2>&1; then
    git -C "$(__git_api__repo)" remote set-url "$1" "$2"
    return
  fi

  git -C "$(__git_api__repo)" remote add "$1" "$2"
}

: <<'PUB_FUN'
Lets every request the clone makes to the server <url> carry HTTP basic
credentials for <user> with <token>, set on the repository's own config the
way a job authenticates as the bot: the token lives in a header and never in
a remote's URL, so no trace or listing of the remotes shows it.

  git_authorize_host https://gitlab.com oauth2 "$GITLAB_PROMOTION_TOKEN"

Usage: git_authorize_host <url> <user> <token>
PUB_FUN
git_authorize_host() {
  __git_authorize_host__credentials="$(printf '%s:%s' "$2" "$3" | base64 | tr -d '\n')"

  git -C "$(__git_api__repo)" config "http.${1}/.extraheader" "Authorization: Basic ${__git_authorize_host__credentials}"
}

: <<'PUB_FUN'
Pushes the tag <tag> this clone holds to <remote>. A tag the remote already
holds at the same commit is nothing to do and succeeds; one it holds at
another commit is refused, since a tag names one commit for good. Non-zero
when the push is refused.

Usage: git_push_tag <remote> <tag>
PUB_FUN
git_push_tag() {
  git -C "$(__git_api__repo)" push --quiet "$1" "refs/tags/${2}:refs/tags/${2}"
}

: <<'PUB_FUN'
Publishes <branch> on <remote> as one empty commit on top of <ref>, carrying
<message>, and prints the commit. The commit is written straight into the
object database, so the checkout keeps the branch, index and working tree it
had. Non-zero when the ref resolves to none or the remote refuses the push:
a branch the remote already holds elsewhere is refused, never forced.

Usage: git_publish_empty_commit origin origin/main promote/1.2.0-rc.1 "promote: 1.2.0-rc.1"
PUB_FUN
git_publish_empty_commit() {
  __git_publish_empty_commit__tip="$(git_commit_of "$2")" || return 1
  __git_publish_empty_commit__tree="$(git_tree_of "$2")" || return 1
  __git_publish_empty_commit__commit="$(git -C "$(__git_api__repo)" commit-tree \
    "$__git_publish_empty_commit__tree" \
    -p "$__git_publish_empty_commit__tip" \
    -m "$4"
  )" || return 1

  git -C "$(__git_api__repo)" push --quiet "$1" "${__git_publish_empty_commit__commit}:refs/heads/${3}" || return 1
  printf '%s\n' "$__git_publish_empty_commit__commit"
}
