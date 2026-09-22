# lib/git/provenance.sh (module)

Whether a branch can be replaced by a commit without losing work: every
commit the branch holds and the commit does not has to be vouched for, by the
trailer `cherry-pick -x` writes naming a source the commit descends from;
failing a trailer, by carrying the same patch as a commit the target has and
the branch does not; failing both, by being an earlier draft of such a
commit, one that shares its parent and differs from it in the version files
alone, which is what a climb leaves behind when it rewrites its record (ADR
000034). A forced branch move reads this verdict before it runs (ADR 000021).

## Public functions

### `git__provenance`

Judges whether <branch> may be force-moved to <target> without losing work.
Prints a struct: clean with the number of side commits vouched for, or the
first commit that is not and the reason, one of the __git__provenance__REASON
words, which git__provenance__reason_text spells out. <masked> names the files
a side commit may differ in from a twin on the target, the version files a
release rewrites; left out, no commit is vouched for by a twin.

  git__provenance released main                      ->  {"clean": true, "commits": 1}
  git__provenance released main '["manifest.json"]'  ->  {"clean": true, "commits": 1}
  git__provenance released main                      ->  {"clean": false, "commit": "3f1c...", "reason": "no-trailer"}

Usage: git__provenance <branch> <target> [<masked>]

### `git__provenance__reason_text`

Prints what the reason <reason>, a word git__provenance answers with, says to
a person.

  git__provenance__reason_text not-ancestor  ->  the cherry-pick source is not an ancestor of the target

Usage: git__provenance__reason_text <reason>

## Private functions

- `__git__provenance__offends`
- `__git__provenance__reason`
- `__git__provenance__patch_on_target`
- `__git__provenance__patch_id_eq`
- `__git__provenance__twin_on_target`
- `__git__provenance__twin_matches`

