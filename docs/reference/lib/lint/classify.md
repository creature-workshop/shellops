# lib/lint/classify.sh (fragment)

What one file is, for the linter: its language (shell, awk, jq or markdown),
its scope (code or tests), and whether it is a file the linter reads at all.
Every check sees a file the same way because every check asks this module;
the language is the one lib/language/api.sh names, kept to the ones the
registry's checks may read.

The answer for a file is one listing line: language, scope and path, separated
by tabs. Paths with a newline or a tab in them cannot ride in that line, so
ops lint refuses them.

## Public functions

### `lint__is_plain_path`

Prints true when <path> has no newline and no tab in it, false otherwise.

### `lint__language`

Prints the language of the file at <path>: shell for .sh, .bats or a shell
shebang, awk for .awk, jq for .jq, markdown for .md. Prints nothing for any
other file. The answer is language__of_path's.

### `lint__is_test_path`

Prints true when one of <path>'s directories is named as one of the <tree>
names, false otherwise. Only whole names count: with tree "test",
testing/x.sh and lib/test.sh are both false.

Usage: lint__is_test_path <path> [tree...]

### `lint__rel_is_excluded`

Prints true when <rel> is one of the <prefix> directories or a path under one,
false otherwise. Only whole names count: with prefix "test", testing/x.sh is
false.

Usage: lint__rel_is_excluded <rel> [prefix...]

### `lint__rel_path`

Prints <path> relative to PROJ when it is under PROJ, and <path> unchanged
otherwise.

### `lint__classify`

Prints the listing line for the file at <path>, or nothing when no check may
read its language. The scope is tests when the PROJ-relative path is under
one of the test <trees> (given one per line), and code otherwise. Reading the
relative path means a PROJ that itself sits under a directory named test does
not make every file a test.

    lint__classify /repo/test/x.bats test  ->  shell<TAB>tests<TAB>/repo/test/x.bats

Usage: lint__classify <path> <trees>

## Private functions


