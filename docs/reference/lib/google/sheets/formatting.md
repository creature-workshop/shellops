# lib/google/sheets/formatting.sh (fragment)

Sheets cell formatting: how a range looks, set from named options and
cleared, and the header every tracker wants.

A format names what it sets and nothing else: number_format (a pattern
such as $#,##0, with number_type naming Google's kind, NUMBER unless
said), bold, wrap, background (#rrggbb), horizontal (LEFT, CENTER,
RIGHT) and vertical (TOP, MIDDLE, BOTTOM). The request's fields mask is
built from the options given, so what a format leaves unnamed stays as
it was. Each verb is one repeatCell request through google__sheets__update over
the grid range the A1 range names.

## Public functions

### `google__sheets__color`

Prints colour $1, written #rrggbb, as Google's Color: red, green and
blue as shares of 255.

    google__sheets__color "#e8eaed"  ->  {"red":0.91,"green":0.918,"blue":0.929}

### `google__sheets__cell_format`

Prints the look format $1 names as Google's CellFormat alone, for a rule
or a request that takes one without a mask; a format naming nothing
prints an empty struct.

    google__sheets__cell_format "$(@obj '.bold' true '.background' '#e8f5e9')"  ->  {"textFormat":{"bold":true},"backgroundColor":{"red":0.91,"green":0.961,"blue":0.914}}

### `google__sheets__format_range`

Gives A1 range $2 in spreadsheet $1 the look format $3 names as the
account in options $4, and leaves what it does not name alone. A format
naming nothing is refused, since it would change nothing.

    google__sheets__format_range 1OtM "'Roles'!I2:L200" "$(@obj '.number_format' '$#,##0' '.number_type' CURRENCY)" "$opts"
    google__sheets__format_range 1OtM "'Roles'!A1:Y1" "$(@obj '.bold' true '.wrap' true '.background' '#e8eaed')" "$opts"

### `google__sheets__clear_format`

Takes every look off A1 range $2 in spreadsheet $1 as the account in
options $3, back to the sheet's default: the inverse of every format.

    google__sheets__clear_format 1OtM "'Roles'!A1:Y1" "$opts"

### `google__sheets__style_header`

Styles the header row of tab $2 in spreadsheet $1 as the account in
options $3 the way every tracker wants it: bold, filled, wrapped, and
frozen, the tab's frozen columns kept as they are.

    google__sheets__style_header 1OtM Roles "$opts"

## Private functions

- `__google__sheets__formatting__wrap_strategy`
- `__google__sheets__formatting__number_format`
- `__google__sheets__formatting__name`
- `__google__sheets__formatting__with_number_format`
- `__google__sheets__formatting__with_bold`
- `__google__sheets__formatting__with_wrap`
- `__google__sheets__formatting__with_background`
- `__google__sheets__formatting__with_horizontal`
- `__google__sheets__formatting__with_vertical`
- `__google__sheets__formatting__masked`
- `__google__sheets__formatting__cell`
- `__google__sheets__formatting__repeat`

