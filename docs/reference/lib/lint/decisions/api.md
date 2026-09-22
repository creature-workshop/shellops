# lib/lint/decisions/api.sh (module)

Enforcement for a repository's decision records, the numbered markdown files
under the folder lint.json names, docs/decisions by default. A record is a
file named <number>-<slug>.md in that folder, or the file adr.md in a
directory named <number>-<slug> in it.

A record's number is how every other file cites it, so a number belongs to one
record. Two branches that each take the next free number both look right until
the second one lands; the check here says so on the branch, by reading the
default branch as well as the working tree.

lib/lint/decisions/form.sh holds a record to the one-page form, in a
repository that asks for it.

## Public functions

### `lint__decisions__adr_number_is_unique`

Prints a finding for each of <files...> that is a decision record under PROJ
whose number another record carries: one beside it in the working tree, or one
the default branch has added since HEAD forked from it. A file that is not a
decision record is passed over. <opts>.config names the folder.

  lint__decisions__adr_number_is_unique "$(@obj)" docs/decisions/000034-a-climb.md
    ->  docs/decisions/000034-a-climb.md:1: number 000034 is taken by 000034-a-bundle.md
  lint__decisions__adr_number_is_unique "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:1: number 000007 is taken by 000007-singlets

Returns 0 when every number is its record's alone, 1 otherwise.

Usage: lint__decisions__adr_number_is_unique <opts> <files...>

### `lint__decisions__folder`

Prints the folder <opts>.config keeps the repository's decision records in,
relative to the repository root.

  lint__decisions__folder "$(@obj)"  ->  docs/decisions

### `lint__decisions__awk`

Runs the decisions awk program <name> with the libraries it reads loaded
ahead of it: lib/path/paths.awk, then what records.awk says about a record's
name and number. The arguments after <name> go to awk as they are.

Usage: lint__decisions__awk number_taken -v folder=docs/decisions

## Private functions

- `__lint__decisions__taken_lines`
- `__lint__decisions__tagged`

