# lib/google/sheets/validation.sh (fragment)

Sheets data validation: what the cells of a range accept, and the
checkbox that is how a boolean column looks.

A rule is Google's DataValidationRule: a condition, whether it is strict
(a value outside it refused rather than flagged), and whether the cell
shows the rule as a control. A checkbox is the boolean condition on a
column of TRUE and FALSE; a dropdown is a list the cell offers; the
general verb takes any rule the caller builds, and clearing removes
whatever rule the range carries. Each is one request through
google__sheets__update over the grid range the A1 range names.

## Public functions

### `google__sheets__set_validation`

Sets rule $3, a DataValidationRule struct, on A1 range $2 in spreadsheet
$1 as the account in options $4: the general case, for a number range, a
date, or a custom formula. A condition's values are strings to Google,
so a number among them is wrapped, as the example does.

    google__sheets__set_validation 1OtM "'Roles'!I2:I200" "$(@obj '.condition.type' NUMBER_GREATER '.condition.values' "$(@arr "$(@obj '.userEnteredValue' "$(@wrap 0)")")" '.strict' true)" "$opts"

### `google__sheets__set_checkbox`

Turns A1 range $2 in spreadsheet $1 into checkboxes as the account in
options $3: a boolean rule, strict, shown as the control, so a column of
TRUE and FALSE reads as ticks.

    google__sheets__set_checkbox 1OtM "'Roles'!Q2:R200" "$opts"

### `google__sheets__set_dropdown`

Offers choices $3, an array of strings, as a dropdown on A1 range $2 in
spreadsheet $1 as the account in options $4: strict, so any other value
is refused, unless the options set strict false, in which case it is
flagged.

    google__sheets__set_dropdown 1OtM "'Roles'!W2:W200" "$(@arr 'Not started' Applied Screen Interviewing Offer Closed)" "$opts"

### `google__sheets__clear_validation`

Removes whatever rule A1 range $2 in spreadsheet $1 carries as the
account in options $3, the inverse of every set here.

    google__sheets__clear_validation 1OtM "'Roles'!Q2:R200" "$opts"

## Private functions

- `__google__sheets__validation__set`
- `__google__sheets__validation__choices`
- `__google__sheets__validation__choice`

