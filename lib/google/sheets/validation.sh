#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets data validation: what the cells of a range accept, and the
checkbox that is how a boolean column looks.

A rule is Google's DataValidationRule: a condition, whether it is strict
(a value outside it refused rather than flagged), and whether the cell
shows the rule as a control. A checkbox is the boolean condition on a
column of TRUE and FALSE; a dropdown is a list the cell offers; the
general verb takes any rule the caller builds, and clearing removes
whatever rule the range carries. Each is one request through
google__sheets__update over the grid range the A1 range names.
FRAGMENT

: <<'FUN'
Sends the setDataValidation request for A1 range $2 in spreadsheet $1
carrying rule $3, or no rule when $3 is empty, as the account in options
$4.
FUN
__google__sheets__validation__set() {
  __google__sheets__validation__set__grid="$(google__sheets__grid_range "$1" "$2" "$4")" || return 1
  __google__sheets__validation__set__request="$(@obj '.setDataValidation.range' "$__google__sheets__validation__set__grid")"
  if @defined "$3"; then
    __google__sheets__validation__set__request="$(@set "$__google__sheets__validation__set__request" '.setDataValidation.rule' "$3")"
  fi
  google__sheets__update "$1" "$__google__sheets__validation__set__request" "$4" > /dev/null
}

: <<'PUB_FUN'
Sets rule $3, a DataValidationRule struct, on A1 range $2 in spreadsheet
$1 as the account in options $4: the general case, for a number range, a
date, or a custom formula. A condition's values are strings to Google,
so a number among them is wrapped, as the example does.

    google__sheets__set_validation 1OtM "'Roles'!I2:I200" "$(@obj '.condition.type' NUMBER_GREATER '.condition.values' "$(@arr "$(@obj '.userEnteredValue' "$(@wrap 0)")")" '.strict' true)" "$opts"
PUB_FUN
google__sheets__set_validation() {
  __google__sheets__validation__set "$1" "$2" "$3" "$4"
}

: <<'PUB_FUN'
Turns A1 range $2 in spreadsheet $1 into checkboxes as the account in
options $3: a boolean rule, strict, shown as the control, so a column of
TRUE and FALSE reads as ticks.

    google__sheets__set_checkbox 1OtM "'Roles'!Q2:R200" "$opts"
PUB_FUN
google__sheets__set_checkbox() {
  __google__sheets__set_checkbox__rule="$(@obj \
    '.condition.type' BOOLEAN \
    '.strict' true \
    '.showCustomUi' true
  )"
  __google__sheets__validation__set "$1" "$2" "$__google__sheets__set_checkbox__rule" "$3"
}

: <<'FUN'
Prints the list condition's values for choices $1, an array of strings,
each as Google's ConditionValue.
FUN
__google__sheets__validation__choices() {
  @map __google__sheets__validation__choice "$1"
}

: <<'FUN'
Prints choice $1 as a ConditionValue, its text kept as text even when it
looks like a number, since Google reads the value as a string.
FUN
__google__sheets__validation__choice() {
  __google__sheets__validation__choice__text="$(@unwrap "$1")"
  __google__sheets__validation__choice__value="$(@wrap "$__google__sheets__validation__choice__text")"
  @obj '.userEnteredValue' "$__google__sheets__validation__choice__value"
}

: <<'PUB_FUN'
Offers choices $3, an array of strings, as a dropdown on A1 range $2 in
spreadsheet $1 as the account in options $4: strict, so any other value
is refused, unless the options set strict false, in which case it is
flagged.

    google__sheets__set_dropdown 1OtM "'Roles'!W2:W200" "$(@arr 'Not started' Applied Screen Interviewing Offer Closed)" "$opts"
PUB_FUN
google__sheets__set_dropdown() {
  __google__sheets__set_dropdown__strict="$(@get "$4" '.strict' true)"
  __google__sheets__set_dropdown__rule="$(@obj \
    '.condition.type' ONE_OF_LIST \
    '.condition.values' "$(__google__sheets__validation__choices "$3")" \
    '.strict' "$__google__sheets__set_dropdown__strict" \
    '.showCustomUi' true
  )"
  __google__sheets__validation__set "$1" "$2" "$__google__sheets__set_dropdown__rule" "$4"
}

: <<'PUB_FUN'
Removes whatever rule A1 range $2 in spreadsheet $1 carries as the
account in options $3, the inverse of every set here.

    google__sheets__clear_validation 1OtM "'Roles'!Q2:R200" "$opts"
PUB_FUN
google__sheets__clear_validation() {
  __google__sheets__validation__set "$1" "$2" "" "$3"
}
