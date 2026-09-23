# lib/tui/api.sh (module)

Tables for a terminal, in the shape tokei prints: a heavy rule, a header
row, a rule, the body rows, a rule, the totals, a closing rule.

  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   Program                       Starts       Share
  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   jq                               478       69.9%
  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

A row is one label, set left in the first column, and any number of cells,
each set right in a column of its own; it arrives as arguments or as one
struct array, the label first. Every row of one table names the
same number of cells, and the rules take that number so they come out the
width of the rows. Column widths are the module's; a caller that needs
others sets SHELLOPS_TUI_LABEL_WIDTH or SHELLOPS_TUI_CELL_WIDTH before importing.

## Public functions

### `tui__width`

The width in columns of a row with $1 cells: the leading space, the label,
and the cells.

  tui__width 2  ->  49

### `tui__rule`

A heavy rule as wide as a row with $1 cells.

### `tui__row`

One row: the label set left, then each cell set right in its own column. The
label and cells arrive either as arguments or as one struct array, so a row
built from struct values needs no unpacking at the call site.

  tui__row jq 478 69.9%             ->  " jq                               478       69.9%"
  tui__row "$(@arr jq 478 69.9%)"   ->  the same row

A lone argument that is not a struct array is a label on its own.

args:
  $1  The label, or a struct array holding the label and the cells
  $@  The cells

| Argument | Meaning |
| --- | --- |
| `$1` | The label, or a struct array holding the label and the cells |
| `$@` | The cells |

## Private functions

- `__tui__row_of`

