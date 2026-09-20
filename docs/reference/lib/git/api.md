# lib/git/api.sh (module)

Local git repository helpers: shallow fetch and diff operations, worktree
detection, and the reading and classification of the git operations a shell
command performs.

Uses PROJ (or GIT_REPO) as the repository root and GIT_REMOTE (default origin)
for fetch operations.

## Public functions

### `git_ref_exists`

Returns 0 when ref resolves to a commit object.

Usage: git_ref_exists <ref>

### `git_commit_of`

The commit <ref> resolves to. Non-zero when it resolves to none.

Usage: git_commit_of origin/main   # -> 9bd382fa...

### `git_tree_of`

The tree <ref> points at. Non-zero when the ref resolves to none.

Usage: git_tree_of origin/main   # -> 4b825dc6...

### `git_trees_match`

Prints true when <ref_a> and <ref_b> hold the same files, false otherwise:
an empty commit on top of a tag holds what the tag holds, so two refs are
compared by tree rather than by commit. Non-zero when either resolves to none.

Usage: git_trees_match HEAD 1.2.3-rc.1

### `git__differing_files`

Prints the files whose content differs between the trees of <ref_a> and
<ref_b>, as a struct array of paths from the repository root; the empty array
when the trees match. Non-zero when either ref resolves to none.

  git__differing_files 1.2.0-beta.1 1.2.0-rc.1  ->  ["manifest.json"]

Usage: git__differing_files <ref_a> <ref_b>

### `git__trees_match_outside`

Prints true when <ref_a> and <ref_b> hold the same files outside <masked>, a
struct array of the paths a difference is allowed in, and false otherwise. A
masked path is spelled from the repository root, or absolute, as the release
files are. Non-zero when either ref resolves to none.

  git__trees_match_outside 1.2.0-beta.1 1.2.0-rc.1 '["manifest.json"]'  ->  true

Usage: git__trees_match_outside <ref_a> <ref_b> <masked>

### `git_file_at`

The file at <path> as <ref> holds it. Non-zero when the ref holds no such
file.

Usage: git_file_at origin/main manifest.json

### `git_tag_date`

ISO-8601 creation date of a tag (creatordate), or empty when the tag does not
exist.

Usage: git_tag_date <tag>   # git_tag_date v0.8.0 -> 2026-06-17T12:40:00+00:00

### `git_default_branch`

The repository's default branch, resolved from origin/HEAD. Falls back to "main"
when origin/HEAD is unset (e.g. a shallow clone that did not fetch it).

Usage: git_default_branch   # -> main

### `git_current_branch`

The checked-out branch, or nothing on a detached HEAD.

Usage: git_current_branch   # -> feat/some-slug, or ""

### `git_ensure_refs_for_diff`

Fetch refs needed for a three-dot diff without cloning full history. Prefers
--shallow-since (override with SHELLOPS_DIFF_SINCE or the since argument);
falls back to a depth-1 fetch of base when it is still missing.

Usage: git_ensure_refs_for_diff <base-ref> <head-ref> [since]

### `git_diff_name_only`

List paths changed on the head side since base diverged (three-dot diff).

Usage: git_diff_name_only <base-ref> <head-ref>

### `git__diff_name_status`

List what changed between two commits' trees, one "<status>TAB<path>" line
per file with the status letter git gives it (A, M, D, T), a rename spelled
as its delete and its add. A two-commit comparison, not a three-dot one: it
names every file whose content differs between the two trees, whichever
side changed it.

  git__diff_name_status 9fa43442 HEAD
  ->  M	lib/string/api.sh
      A	lib/string/new.sh

Usage: git__diff_name_status <base-commit> <head-commit>

### `git_diff_added_name_only`

List the paths git reports as added (status A) on the head side since base
diverged. A rename or copy is not an addition, so it is excluded.

Usage: git_diff_added_name_only <base-ref> <head-ref>

### `git__added_upstream`

Prints the paths under <dir> that <ref> has added since HEAD forked from it,
one per line. A file <ref> renamed counts under its new name, since that name
is new to HEAD. Prints nothing when <ref> resolves to no commit.

  git__added_upstream origin/main docs/decisions
    ->  docs/decisions/000035-a-seed.md

Usage: git__added_upstream <ref> <dir>

### `git_commit_text`

Print the subject and body of every commit in <range>, one after another.

A range git cannot resolve prints nothing rather than failing. The baseline of a
pushed range can be missing for reasons that are not this caller's problem: a
force-push that dropped it, or a shallow clone that never fetched it.

Usage: git_commit_text "abc123..def456"

### `git_recent_range`

Print the range covering the last <depth> commits, as <sha>..HEAD, or nothing
when the history does not reach back that far.

For callers with no better baseline to work from. Emptiness has to be the answer
for a young or shallow repository, since HEAD~<depth> would otherwise name a
commit git cannot resolve and every reader of the range would have to cope.

--verify --quiet is what makes that reliable: a bare `rev-parse HEAD~10` prints
its own argument back when it cannot resolve it, so the caller gets the string
"HEAD~10" and a failure at the same time.

Usage: git_recent_range 10

### `git_show_first_line`

Print the first line of path at ref (for shebang checks on deleted files).

Usage: git_show_first_line <ref> <path>

### `git_show_file`

Print the whole of <path> as it stands at <ref>. A path or ref git cannot
resolve prints nothing rather than failing: the file did not exist there, or
the ref was never fetched, and either way the caller has no content to read.

Usage: git_show_file <ref> <path>

### `git_index_path`

Print <path> as the index spells it: relative to the repository root.

A pathspec on the command line may be absolute, but an index or tree lookup
(`git show :<path>`) may not, so anything reading a staged blob converts first.
A path already relative is returned unchanged.

Usage: git_index_path <path>

### `git_staged_added_lines`

Print the new-file line numbers added to <path> in the staged diff (--cached),
one per line. Read from the -U0 hunk headers: `@@ -a,b +c,d @@` adds the d lines
starting at c (a single-line hunk omits ,d and adds one line at c).

Usage: git_staged_added_lines <path>

### `git_submodule_paths`

Print submodule paths declared in .gitmodules.

Usage: git_submodule_paths

### `git_tracked_files`

Print the files under a directory, one per line, relative to it and in byte
order: the git index when the directory is inside a work tree, otherwise a
hidden-path-pruned find (for non-repo trees, e.g. test fixtures). Both
branches list in the same order, so a caller's output never depends on the
filesystem.

args:
  $1  The directory to list (defaults to the repo root)

Usage: git_tracked_files "$dir"

| Argument | Meaning |
| --- | --- |
| `$1` | The directory to list (defaults to the repo root) |

### `git_main_worktree_root`

Prints the root of the main worktree <path> lies in -- the primary checkout,
whose <root>/.git is a directory, unlike a linked worktree's .git file -- or
nothing for a path in a linked worktree or outside any repository. A path that
does not exist yet resolves through its nearest existing ancestor.

Usage: git_main_worktree_root /repo/new/file.txt   # -> /repo

### `git_is_main_worktree`

Prints true when <path> lies in a main worktree, false for a linked worktree
and for a path outside any repository.

Usage: git_is_main_worktree "$dir"

### `git_info_exclude`

Prints the exclude file of the repository <dir> lies in -- the ignore list
git keeps beside .gitignore for one clone alone, read by git and by cargo --
or nothing for a directory outside any repository. The file need not exist.

Usage: git_info_exclude /repo/crate   # -> /repo/.git/info/exclude

### `git_branch_exists`

Prints true when <branch> is a local branch of the repository, false otherwise.

Usage: git_branch_exists feat/some-slug

### `git_worktree_clean`

Prints true when the worktree at <path> has no uncommitted or untracked
changes, false otherwise. Submodule state does not count: a submodule's HEAD
is the pointer's business, not the worktree's.

Usage: git_worktree_clean "$path"

### `git_remote_branch_gone`

Prints true when <branch> tracks a remote branch that no longer exists, false
when it tracks nothing or the remote branch is still there. Reads the
tracking state as of the last fetch; fetch with --prune first for a current
answer.

Usage: git_remote_branch_gone feat/some-slug

### `git_fetch_prune`

Fetches <remote> (default: GIT_REMOTE or origin) and drops the tracking refs
of branches it has deleted, so git_remote_branch_gone and git_branch_merged
answer for the remote as it is now. A repository with no such remote fetches
nothing.

Usage: git_fetch_prune
       git_fetch_prune upstream

### `git_branch_delete`

Deletes the local <branch>, merged or not. Deleting a branch that does not
exist is not an error: the state asked for is the state reached either way.

Usage: git_branch_delete feat/some-slug

### `git_submodule_init`

Checks out the submodule at <path> in the worktree at <root> (default: the
repository) when its checkout is missing, at the commit the worktree records.
An existing checkout is left as it stands, however its HEAD sits: moving it
back to the recorded commit would discard a bump in progress.

Usage: git_submodule_init shell/.ops
       git_submodule_init shell/.ops "$worktree"

### `git_branch_merged`

Prints true when <branch>'s work is on <target> (default: the remote's default
branch), false otherwise. The work is there when the branch's tip is an
ancestor of the target, or when the branch was pushed and the remote has since
deleted it -- which is what a squash merge leaves, since the squashed commit is
not the branch's own.

Usage: git_branch_merged feat/some-slug            # against origin/main
       git_branch_merged feat/some-slug origin/dev

### `git_worktree_add`

Checks out <branch> at <path> as a linked worktree of the repository. A branch
that does not exist yet is created from <start-point> (default: the remote's
default branch, fetched first so it starts at the remote's current tip).

Usage: git_worktree_add "$path" feat/some-slug
       git_worktree_add "$path" feat/some-slug origin/dev

### `git_worktree_checkout`

Checks out <commit> at <path> as a linked worktree with a detached HEAD: the
tree of one commit to read or run, no branch made or moved.

Usage: git_worktree_checkout "$path" "$sha"

### `git_worktree_remove`

Deletes the linked worktree at <path> and drops it from the repository's
worktree list. This is the sequence `git worktree remove` refuses on a tree
holding a submodule, --force included. The branch the worktree had checked
out is left in place. No safety check is made here: the caller decides what a
tree must satisfy before it goes.

Usage: git_worktree_remove "$path"

### `git_push_class`

Prints the push classification of a command against a space-separated
protected-branch list: "protected" when a push names a protected branch in a
refspec or branch argument, "bare<TAB>path" when a push gives no refspec (path
is its `git -C` argument, possibly empty), "none" otherwise. Command operators
split the command into segments judged alone; a protected finding outranks a
bare one.

Usage: git_push_class "$command" "main master"

### `git_command_invocations`

Prints the git invocations a shell command runs as a struct array, one element
per simple command whose command word is git, in command order:

  dir   the path given to `git -C`, or empty
  verb  the git verb, or empty for a bare `git`
  args  the verb's arguments, a string array

The shell-aware lexer does the reading: command operators and `$( )`,
backtick, and process substitutions split the command; an assignment or
wrapper before the command word, git's own flags before the verb (-C and -c
carry an argument), and redirections are no part of the invocation; quoted
arguments and heredoc bodies never stand as commands.

  git_command_invocations 'cd x && git -C /r pull --ff-only 2>&1; echo "$(git log -1)"'
  -> [{"dir":"/r","verb":"pull","args":["--ff-only"]},
      {"dir":"","verb":"log","args":["-1"]}]

## Private functions

`__git_api__repo`, `__git__path_from_root`, `__git__path_masked`, `__git__path_eq`, `__git_tracked_files__find`, `__git_api__fetch_remote_of`, `__git_api__collect_invocations`, `__git_api__invocation`

## Constants and variables

### `__git_api__TAB` (private constant)

The lexer output's separator between an invocation's fields: a tab.

### `__git_api__WORD_SEPARATOR` (private constant)

The lexer output's separator between an invocation's arguments: a control
character no shell word contains.

