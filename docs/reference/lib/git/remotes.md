# lib/git/remotes.sh (module)

Remotes beyond origin: naming one for a repository elsewhere, letting the
clone push to that host as a bot, pushing a tag to a remote, and publishing a
branch that carries one empty commit. A tag the remote already holds at the
same commit is a quiet success; at another commit it is a refusal.

## Public functions

### `git__remote_set`

Points the remote <name> at <url>, adding the remote when the clone has none
by that name and moving it when it has. Prints nothing.

Usage: git__remote_set <name> <url>

### `git__authorize_host`

Lets every request the clone makes to the server <url> carry HTTP basic
credentials for <user> with <token>, set on the repository's own config the
way a job authenticates as the bot: the token lives in a header and never in
a remote's URL, so no trace or listing of the remotes shows it.

  git__authorize_host https://gitlab.com oauth2 "$GITLAB_PROMOTION_TOKEN"

Usage: git__authorize_host <url> <user> <token>

### `git__push_tag`

Pushes the tag <tag> this clone holds to <remote>. A tag the remote already
holds at the same commit is nothing to do and succeeds; one it holds at
another commit is refused, since a tag names one commit for good. Non-zero
when the push is refused.

Usage: git__push_tag <remote> <tag>

### `git__publish_empty_commit`

Publishes <branch> on <remote> as one empty commit on top of <ref>, carrying
<message>, and prints the commit. The commit is written straight into the
object database, so the checkout keeps the branch, index and working tree it
had. Non-zero when the ref resolves to none or the remote refuses the push:
a branch the remote already holds elsewhere is refused, never forced.

Usage: git__publish_empty_commit origin origin/main promote/1.2.0-rc.1 "promote: 1.2.0-rc.1"

### `git__remotes__host`

Prints the host the remote <name> points at, with the user and the port left
off. Non-zero, printing nothing, when the clone has no remote by that name or
its URL names no host.

  git__remotes__host origin  ->  gitlab.example.com
    (for ssh://git@gitlab.example.com:2223/group/repo.git
     or git@gitlab.example.com:group/repo.git)

Usage: git__remotes__host <name>

### `git__remotes__path`

Prints the repository path the remote <name> points at, every group included,
without the leading slash or the trailing .git. Non-zero, printing nothing,
when the clone has no remote by that name or its URL names no path.

  git__remotes__path origin  ->  group/sub/repo
    (for ssh://git@gitlab.example.com:2223/group/sub/repo.git
     or git@gitlab.example.com:group/sub/repo.git)

Usage: git__remotes__path <name>

### `git__remotes__has_ref`

Prints true when <remote> holds <ref>, false when it does not. Non-zero when
the remote cannot be asked, so a missing ref and an unreachable remote never
read the same.

  git__remotes__has_ref origin refs/notes/testing-trace  ->  true

Usage: git__remotes__has_ref <remote> <ref>

### `git__remotes__fetch_ref`

Fetches <ref> from <remote> into the same name here, replacing what the
clone held under it. Non-zero when the remote does not hold the ref or
cannot be asked; git__remotes__has_ref says which beforehand.

  git__remotes__fetch_ref origin refs/notes/testing-trace

Usage: git__remotes__fetch_ref <remote> <ref>

## Private functions

- `__git__remote_url`
- `__git__url_host`
- `__git__scp_host`
- `__git__url_path`
- `__git__scp_path`
- `__git__trimmed_path`

