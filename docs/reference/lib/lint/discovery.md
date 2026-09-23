# lib/lint/discovery.sh (fragment)

Which files a lint run looks at.

A run builds one listing up front: one line per file, with its language,
scope and path (see classify.sh). Each check then takes the lines whose
language and scope it reads. Building the listing once means every file is
classified once, and every check agrees on what each file is.

With no files named, the listing is the git index under PROJ. The index rather
than a directory walk, because an ignored checkout inside the tree -- a
worktree, a vendored copy, a coverage run -- is not this repository's code,
and findings against it are findings nobody here can fix. With files named,
each is listed as given, tracked or not. lint.json's `exclude` directories
apply to files under PROJ and never to a file named from outside it.

## Public functions

### `lint__discover_tracked`

Prints the listing of every tracked file a check may read under PROJ, as
absolute paths, leaving out <config>'s exclude directories.

Usage: lint__discover_tracked <config>

### `lint__select_named`

Prints the listing of the named <paths>, given one per line: each that exists
and is a file a check may read, as named. <config>'s exclude directories apply
to a path under PROJ; a path from outside PROJ is the caller's to choose.

Usage: lint__select_named <config> <paths>

### `lint__files_for`

Prints, one per line, the paths in <listing> whose language is in <languages>
and whose scope is in <scopes>. Both are struct arrays: what a check's
@languages and @scopes roles return.

Usage: lint__files_for <listing> <languages> <scopes>

## Private functions

- `__lint__discovery__exclude_lines`
- `__lint__discovery__test_tree_lines`
- `__lint__discovery__classify_tracked`
- `__lint__discovery__classify_named`
- `__lint__discovery__named_is_excluded`
- `__lint__discovery__select_lines`

