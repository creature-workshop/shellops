# lib/git/provenance.sh (module)

Whether a branch can be replaced by a commit without losing work: every
commit the branch holds and the commit does not has to be vouched for, by the
trailer `cherry-pick -x` writes naming a source the commit descends from, or
failing a trailer, by carrying the same patch as a commit the target has and
the branch does not. A forced branch move reads this verdict before it runs
(ADR 000021).

## Public functions

### `git_provenance`

Judges whether <branch> may be force-moved to <target> without losing work.
Prints a struct: clean with the number of side commits vouched for, or the
first commit that is not and why.

  git_provenance released main  ->  {"clean": true, "commits": 1}
  git_provenance released main  ->  {"clean": false, "commit": "3f1c...", "reason": "..."}

Usage: git_provenance <branch> <target>

## Private functions

`__git_provenance__offends`, `__git_provenance__reason`, `__git_provenance__patch_on_target`, `__git_provenance__patch_id_eq`

