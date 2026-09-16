#!/bin/sh

import "$SHELLOPS_DIR/lib/git/api.sh"

: <<'DOC'
Remotes beyond origin: naming one for a repository elsewhere, letting the
clone push to that host as a bot, and pushing a tag to a remote. A tag the
remote already holds at the same commit is a quiet success; at another
commit it is a refusal.
DOC

: <<'DOC'
Points the remote <name> at <url>, adding the remote when the clone has none
by that name and moving it when it has. Prints nothing.

Usage: git_remote_set <name> <url>
DOC
git_remote_set() {
  if git -C "$(__git_api__repo)" remote get-url "$1" >/dev/null 2>&1; then
    git -C "$(__git_api__repo)" remote set-url "$1" "$2"
    return
  fi

  git -C "$(__git_api__repo)" remote add "$1" "$2"
}

: <<'DOC'
Lets every request the clone makes to the server <url> carry HTTP basic
credentials for <user> with <token>, set on the repository's own config the
way a job authenticates as the bot: the token lives in a header and never in
a remote's URL, so no trace or listing of the remotes shows it.

  git_authorize_host https://gitlab.com oauth2 "$GITLAB_PROMOTION_TOKEN"

Usage: git_authorize_host <url> <user> <token>
DOC
git_authorize_host() {
  __git_authorize_host__credentials="$(printf '%s:%s' "$2" "$3" | base64 | tr -d '\n')"

  git -C "$(__git_api__repo)" config "http.${1}/.extraheader" "Authorization: Basic ${__git_authorize_host__credentials}"
}

: <<'DOC'
Pushes the tag <tag> this clone holds to <remote>. A tag the remote already
holds at the same commit is nothing to do and succeeds; one it holds at
another commit is refused, since a tag names one commit for good. Non-zero
when the push is refused.

Usage: git_push_tag <remote> <tag>
DOC
git_push_tag() {
  git -C "$(__git_api__repo)" push --quiet "$1" "refs/tags/${2}:refs/tags/${2}"
}
