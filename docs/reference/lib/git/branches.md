# lib/git/branches.sh (module)

Branches on a remote: reading where one points, and moving one to a commit
under a lease on what the remote holds, so a branch that moved since it was
read rejects the push rather than being overwritten.

## Public functions

### `git__remote_branch_tip`

Prints the commit <branch> points at on <remote>, fetched fresh; nothing when
the remote has no such branch.

Usage: git__remote_branch_tip <remote> <branch>

### `git__force_move_branch`

Points <branch> on <remote> at <target>, forcing the move, with a lease on
<current>: the push is rejected when the remote's branch is not at <current>
any more. An empty <current> is the lease that the branch does not exist yet,
so the push creates it. <options>, when given, are push options the forge
reads, each sent as --push-option; left out, none is sent. Non-zero when the
push is rejected.

Usage: git__force_move_branch <remote> <branch> <current> <target> [<options>]

  git__force_move_branch origin main 7d681d79 HEAD '["ci.skip"]'

## Private functions

- `__git__branches__push_option_flag`

