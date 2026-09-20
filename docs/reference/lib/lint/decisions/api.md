# lib/lint/decisions/api.sh (module)

Enforcement for a repository's decision records, the numbered markdown files
under docs/decisions.

A record's number is how every other file cites it, so a number belongs to one
record. Two branches that each take the next free number both look right until
the second one lands; the check here says so on the branch, by reading the
default branch as well as the working tree.

## Public functions

### `lint__decisions__adr_number_is_unique`

Prints a finding for each of <files...> that is a decision record under PROJ
whose number another record carries: one beside it in the working tree, or one
the default branch has added since HEAD forked from it. A file that is not a
decision record is passed over.

  lint__decisions__adr_number_is_unique "$(@obj)" docs/decisions/000034-a-climb.md
    ->  docs/decisions/000034-a-climb.md:1: number 000034 is taken by 000034-a-bundle.md

Returns 0 when every number is its record's alone, 1 otherwise.

Usage: lint__decisions__adr_number_is_unique <opts> <files...>

## Private functions

`__lint__decisions__taken_lines`, `__lint__decisions__tagged`

