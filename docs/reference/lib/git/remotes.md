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

### `git__remotes__push_ref`

Pushes <ref> to <remote> under the same name, so the remote holds what the
clone does; a remote already holding it is nothing to do. Non-zero when the
remote refuses it, as it does a ref moved past what the clone holds, or
cannot be reached.

  git__remotes__push_ref origin refs/notes/testing-trace

Usage: git__remotes__push_ref <remote> <ref>

### `git__remotes__push_expecting`

Pushes <commit> to <ref> on <remote> only while the remote still holds <ref>
at <expected>; an empty <expected> means the remote must not hold the ref at
all. Prints true when the push landed or the remote already held it there,
false when the remote refused it because the ref had moved, and fails when
the remote could not be asked, so a lost race and a lost network never read
the same.

  git__remotes__push_expecting origin refs/scheduler/lease/landing '' 9a02...  ->  true

args:
  $1  The remote
  $2  The ref on the remote
  $3  The commit the remote is expected to hold under it, or empty for none
  $4  The commit to push

| Argument | Meaning |
| --- | --- |
| `$1` | The remote |
| `$2` | The ref on the remote |
| `$3` | The commit the remote is expected to hold under it, or empty for none |
| `$4` | The commit to push |

### `git__remotes__push_atomic_expecting`

Pushes every <refspec> to <remote> in one atomic push together with <ref>
held at <expected>, so the writes land only while the remote still holds
<ref> there and none of them lands otherwise: a tick's fence, its lease
pushed with its work. Prints true when they all landed, false when the
remote refused any of them, and fails when the remote could not be asked.

  git__remotes__push_atomic_expecting origin refs/scheduler/lease/landing 9a02... HEAD:refs/heads/main  ->  true

args:
  $1     The remote
  $2     The ref the push is conditioned on
  $3     The commit the remote is expected to hold under it
  $4...  The refspecs to push with it

| Argument | Meaning |
| --- | --- |
| `$1` | The remote |
| `$2` | The ref the push is conditioned on |
| `$3` | The commit the remote is expected to hold under it |

## Private functions

- `__git__remote_url`
- `__git__url_host`
- `__git__scp_host`
- `__git__url_path`
- `__git__scp_path`
- `__git__trimmed_path`
- `__git__remotes__push_outcome`
- `__git__remotes__refused`

