# lib/git/attributes/api.sh (module)

The .gitattributes file as data. A rule is a pattern and the attributes git
gives every path the pattern matches, and a file is a struct array of rules,
first line first:

  git__attributes__read "$repo"
    ->  [{"pattern": "*", "attributes": ["filter=lfs", "diff=lfs", "merge=lfs", "-text"]}]

An attribute keeps git's own spelling: "text" sets it, "-text" unsets it,
"!text" leaves it unspecified and "filter=lfs" gives it a value.

## Public functions

### `git__attributes__read`

Prints the rules the .gitattributes of the directory <dir> holds, as a
struct array in the file's order; the empty array when the directory has no
such file or the file holds no rule. A blank line or a comment is no rule,
and a rule's pattern is its first word.

Usage: git__attributes__read <dir>

### `git__attributes__write`

Writes the rules <rules>, a struct array, as the .gitattributes of the
directory <dir>: one rule per line in the order given, in place of the file
that was there. Prints nothing.

  git__attributes__write "$repo" "$(git__attributes__lfs_everything)"

Usage: git__attributes__write <dir> <rules>

### `git__attributes__rule`

Prints the rule that gives every path matching <pattern> the attributes
<attributes>, a struct array in git's spelling.

  git__attributes__rule '*.md' "$(@arr text diff=markdown)"
    ->  {"pattern": "*.md", "attributes": ["text", "diff=markdown"]}

Usage: git__attributes__rule <pattern> <attributes>

### `git__attributes__lfs_tracked`

Prints the rule git-lfs writes for a pattern it tracks: every path matching
<pattern> is stored as an LFS object, and is never diffed or merged as text.

  git__attributes__lfs_tracked '*.bin'
    ->  {"pattern": "*.bin", "attributes": ["filter=lfs", "diff=lfs", "merge=lfs", "-text"]}

Usage: git__attributes__lfs_tracked <pattern>

### `git__attributes__lfs_everything`

Prints the rules of a repository that holds every file as an LFS object
except .gitattributes itself, which stays a plain text file so that git can
read the rules: what a data store's branch carries.

Usage: git__attributes__lfs_everything

## Private functions

- `__git__attributes__rule_of_line`
- `__git__attributes__print_rule`

