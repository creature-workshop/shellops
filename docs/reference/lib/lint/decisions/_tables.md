# lib/lint/decisions/_tables.sh (fragment)

The tables of a one-page decision record, for a repository that names the
form (lib/lint/decisions/form.sh).

A table is a figure: a file of its own beside the record's adr.md, at
<folder>/<number>-<slug>/tables/<name>.md, and never a record. Its first line
is an H1, the table's title. A summary follows, saying why the table matters,
within a quarter to half of the page the record itself has. A "## Glossary"
section follows the summary, saying what each column means and what one row
is, and one Markdown table follows the glossary. The record beside the file
references every table file it holds as a link whose text is "Table <k>: "
and the table's title and whose target is tables/<name>.md, and keeps no
table of its own in a fenced block.

Each rule is a check of its own: the shape of a table file, and the record's
references. In a repository that names no form, both pass every file.

## Public functions

### `lint__decisions__tables__shape`

Prints a finding for each part of the table shape a table file among
<files...> is missing: the H1, the summary within its budget, the glossary,
the one table after it. A file that is not a table file is passed over.

  lint__decisions__tables__shape "$opts" adrs/000007-fragments/tables/kinds.md
    ->  adrs/000007-fragments/tables/kinds.md:1: the summary is followed by a "## Glossary" section

Returns 0 when every table file has the shape, 1 otherwise.

Usage: lint__decisions__tables__shape <opts> <files...>

### `lint__decisions__tables__reference`

Prints a finding for each table file beside a record among <files...> that
the record does not reference as [Table <k>: <the table's title>](tables/<name>.md),
for each such link to no table file or with another text, and for each table
the record keeps in a fenced block. A table file among <files...> brings the
record beside it under check. A file that is neither is passed over.

  lint__decisions__tables__reference "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:1: the record references its table: [Table <k>: The kinds of change](tables/kinds.md)

Returns 0 when every record references its tables, 1 otherwise.

Usage: lint__decisions__tables__reference <opts> <files...>

### `lint__decisions__tables__is_table`

Prints true when <path> names a table file of a decision record under
<folder>, false otherwise.

  lint__decisions__tables__is_table adrs adrs/000007-fragments/tables/kinds.md  ->  true
  lint__decisions__tables__is_table adrs adrs/000007-fragments/adr.md           ->  false
  lint__decisions__tables__is_table adrs adrs/template/tables/kinds.md          ->  false

Usage: lint__decisions__tables__is_table <folder> <path>

## Private functions

- `__lint__decisions__tables__shape_each`
- `__lint__decisions__tables__shape_one`
- `__lint__decisions__tables__records_of`
- `__lint__decisions__tables__record_of`
- `__lint__decisions__tables__reference_each`
- `__lint__decisions__tables__reference_one`
- `__lint__decisions__tables__files_beside`

