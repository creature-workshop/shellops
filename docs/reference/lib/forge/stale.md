# lib/forge/stale.sh (module)

Whether the run a job belongs to is still worth finishing.

Under semi-linear merge a run is spent the moment nothing will merge its
commit: the merge request closed, a push moved its head, main moved under a
rebased tree that must be rebased again, or a second run of the same commit
was already going. The forge retires a run only when a new push to the same
merge request supersedes it; the rest hold a runner slot until they finish
on a commit nothing will merge. This module reads the facts off the forge
once per judgement and names the first reason that holds, so a job can stop
its own run.

The judgement fails open: a forge it cannot reach is no verdict at all, and
the caller carries on, since a slot spent on a healthy run costs less than a
healthy run killed on a hiccup.

## Public functions

### `forge__stale__reason`

Prints why the current run is stale, or an empty line when it is not, and
fails when the forge could not be asked.

The reasons, in the order they are judged:

  closed       the merge request is merged or closed
  superseded   the merge request's head is another commit
  base-moved   a landing run whose merge request was rebased onto a commit
               that is no longer the target branch's head
  duplicate    an older run of the same commit on the same ref is running

A run outside a merge request, on main or a tag, can only be a duplicate.

  forge__stale__reason "$(@set "$(forge__new_run_options)" '.token' "$token")"
  -> superseded

args:
  $1  Forge options (.token; .owner and .repo optional)

| Argument | Meaning |
| --- | --- |
| `$1` | Forge options (.token; .owner and .repo optional) |

### `forge__stale__cancel_current`

Cancels the current run, every job in it included, this one among them.

args:
  $1  Forge options (.token; .owner and .repo optional)

| Argument | Meaning |
| --- | --- |
| `$1` | Forge options (.token; .owner and .repo optional) |

## Private functions

- `__forge__stale__facts`
- `__forge__stale__target_head`
- `__forge__stale__holds`
- `__forge__stale__closed`
- `__forge__stale__superseded`
- `__forge__stale__base_moved`
- `__forge__stale__duplicate`
- `__forge__stale__older`

## Constants and variables

### `forge__stale__REASON` (public constant)

The reasons a run is stale, in the order they are judged. Public because
the guard spells each one for the log, and a caller may dispatch on them.

