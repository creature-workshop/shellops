# lib/google/sheets/conditional.sh (fragment)

Sheets conditional formats: a rule that colours cells by their value.

A rule names one test, the same tests a filter criterion takes plus a
formula (=$W2="Applied", written for the range's first row), and the
look the cells take when it holds, in the words a cell format takes:
bold, background, and the rest. Google keeps a tab's rules in an ordered
list and addresses each by its index, which shifts when one before it
goes; so an add lands at the end unless the options say where, a delete
prints the rules left as they now stand, and a caller never trusts an
index it read before a change.

## Public functions

### `google__sheets__list_conditional_formats`

Prints the conditional-format rules of the tab titled $2 in spreadsheet
$1 as the account in options $3, in the order they apply, each with the
index Google addresses it by.

    google__sheets__list_conditional_formats 1OtM Roles "$opts"  ->  [{"index":0,"ranges":[{…}],"booleanRule":{"condition":{…},"format":{…}}}]

### `google__sheets__add_conditional_format`

Adds rule $3 over A1 range $2 of spreadsheet $1 as the account in
options $4, at the index the options name or after the tab's last rule,
and prints the index it took.

    google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.formula' '=$W2="Applied"' '.background' '#e8f5e9')" "$opts"  ->  0

### `google__sheets__update_conditional_format`

Replaces the rule at index $3 of the tab A1 range $2 names in
spreadsheet $1 with rule $4 over that range, as the account in options
$5. Prints nothing.

    google__sheets__update_conditional_format 1OtM "'Roles'!A2:Y200" 0 "$(@obj '.formula' '=$W2="Applied"' '.bold' true)" "$opts"

### `google__sheets__delete_conditional_format`

Deletes the rule at index $3 of the tab titled $2 in spreadsheet $1 as
the account in options $4, and prints the tab's rules as they now stand,
since every index after the one gone has moved up by one.

    google__sheets__delete_conditional_format 1OtM Roles 0 "$opts"  ->  [{"index":0,…}]

## Private functions

- `__google__sheets__conditional__rules`
- `__google__sheets__conditional__rule`
- `__google__sheets__conditional__next_index`

