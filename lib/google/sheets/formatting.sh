#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/dimensions.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets cell formatting: how a range looks, set from named options and
cleared, and the header every tracker wants.

A format names what it sets and nothing else: number_format (a pattern
such as $#,##0, with number_type naming Google's kind, NUMBER unless
said), bold, wrap, background (#rrggbb), horizontal (LEFT, CENTER,
RIGHT) and vertical (TOP, MIDDLE, BOTTOM). The request's fields mask is
built from the options given, so what a format leaves unnamed stays as
it was. Each verb is one repeatCell request through google__sheets__update over
the grid range the A1 range names.
FRAGMENT

__google__sheets__formatting__DIR="$SHELLOPS_DIR/lib/google/sheets"
__google__sheets__formatting__HEADER_FILL="#e8eaed"

: <<'PUB_FUN'
Prints colour $1, written #rrggbb, as Google's Color: red, green and
blue as shares of 255.

    google__sheets__color "#e8eaed"  ->  {"red":0.91,"green":0.918,"blue":0.929}
PUB_FUN
google__sheets__color() {
  printf '%s\n' "$1" | awk -f "$__google__sheets__formatting__DIR/rgb.awk"
}

: <<'FUN'
Prints the wrap strategy for wrap $1: cells wrap when it is true and
overflow when it is false, Google's two answers to a long value.
FUN
__google__sheets__formatting__wrap_strategy() {
  if @is_true "$1"; then
    printf 'WRAP\n'
  else
    printf 'OVERFLOW_CELL\n'
  fi
}

: <<'FUN'
Prints the number format for pattern $1 of kind $2.
FUN
__google__sheets__formatting__number_format() {
  @obj '.type' "$2" '.pattern' "$1"
}

: <<'FUN'
Prints cell $1 with value $3 written at userEnteredFormat path $2 and
the path added to its fields: the one step every option takes, so the
format and the mask never disagree about what is set.
FUN
__google__sheets__formatting__name() {
  @let "$1" __google__sheets__formatting__name__ format fields
  __google__sheets__formatting__name__format="$(@set "$__google__sheets__formatting__name__format" ".$2" "$3")"
  __google__sheets__formatting__name__path="$(@wrap "userEnteredFormat.$2")"
  __google__sheets__formatting__name__fields="$(@push "$__google__sheets__formatting__name__fields" "$__google__sheets__formatting__name__path")"
  @obj '.format' "$__google__sheets__formatting__name__format" '.fields' "$__google__sheets__formatting__name__fields"
  @unlet __google__sheets__formatting__name__ format fields
}

: <<'FUN'
Prints cell $1 with the number format $2 names, when it names one: the
pattern under number_format, of the kind number_type says.
FUN
__google__sheets__formatting__with_number_format() {
  @let "$2" __google__sheets__formatting__with_number_format__ number_format number_type
  @defined "$__google__sheets__formatting__with_number_format__number_type" || __google__sheets__formatting__with_number_format__number_type=NUMBER
  if ! @defined "$__google__sheets__formatting__with_number_format__number_format"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__with_number_format__value="$(__google__sheets__formatting__number_format "$__google__sheets__formatting__with_number_format__number_format" "$__google__sheets__formatting__with_number_format__number_type")"
  __google__sheets__formatting__name "$1" numberFormat "$__google__sheets__formatting__with_number_format__value"
  @unlet __google__sheets__formatting__with_number_format__ number_format number_type
}

: <<'FUN'
Prints cell $1 with the bold $2 names, when it names one.
FUN
__google__sheets__formatting__with_bold() {
  __google__sheets__formatting__with_bold__bold="$(@get "$2" '.bold' '')"
  if ! @defined "$__google__sheets__formatting__with_bold__bold"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__name "$1" textFormat.bold "$__google__sheets__formatting__with_bold__bold"
}

: <<'FUN'
Prints cell $1 with the wrap $2 names, when it names one, as the
strategy it stands for.
FUN
__google__sheets__formatting__with_wrap() {
  __google__sheets__formatting__with_wrap__wrap="$(@get "$2" '.wrap' '')"
  if ! @defined "$__google__sheets__formatting__with_wrap__wrap"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__with_wrap__strategy="$(__google__sheets__formatting__wrap_strategy "$__google__sheets__formatting__with_wrap__wrap")"
  __google__sheets__formatting__name "$1" wrapStrategy "$__google__sheets__formatting__with_wrap__strategy"
}

: <<'FUN'
Prints cell $1 with the background $2 names, when it names one, as
Google's Color.
FUN
__google__sheets__formatting__with_background() {
  __google__sheets__formatting__with_background__background="$(@get "$2" '.background' '')"
  if ! @defined "$__google__sheets__formatting__with_background__background"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__with_background__color="$(google__sheets__color "$__google__sheets__formatting__with_background__background")"
  __google__sheets__formatting__name "$1" backgroundColor "$__google__sheets__formatting__with_background__color"
}

: <<'FUN'
Prints cell $1 with the horizontal alignment $2 names, when it names one.
FUN
__google__sheets__formatting__with_horizontal() {
  __google__sheets__formatting__with_horizontal__horizontal="$(@get "$2" '.horizontal' '')"
  if ! @defined "$__google__sheets__formatting__with_horizontal__horizontal"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__name "$1" horizontalAlignment "$__google__sheets__formatting__with_horizontal__horizontal"
}

: <<'FUN'
Prints cell $1 with the vertical alignment $2 names, when it names one.
FUN
__google__sheets__formatting__with_vertical() {
  __google__sheets__formatting__with_vertical__vertical="$(@get "$2" '.vertical' '')"
  if ! @defined "$__google__sheets__formatting__with_vertical__vertical"; then
    printf '%s\n' "$1"
    return 0
  fi
  __google__sheets__formatting__name "$1" verticalAlignment "$__google__sheets__formatting__with_vertical__vertical"
}

: <<'FUN'
Prints cell $1 with its fields joined into the mask a repeatCell takes.
FUN
__google__sheets__formatting__masked() {
  @let "$1" __google__sheets__formatting__masked__ format fields
  __google__sheets__formatting__masked__mask="$(@join "$__google__sheets__formatting__masked__fields" ",")"
  @obj '.format' "$__google__sheets__formatting__masked__format" '.fields' "$__google__sheets__formatting__masked__mask"
  @unlet __google__sheets__formatting__masked__ format fields
}

: <<'FUN'
Prints the userEnteredFormat format $1 sets, and beside it the fields it
names, as {format, fields}: only what the format says is written, and
only those paths go in the mask.
FUN
__google__sheets__formatting__cell() {
  __google__sheets__formatting__cell__format="$(@obj)"
  __google__sheets__formatting__cell__fields="$(@arr)"
  __google__sheets__formatting__cell__cell="$(@obj '.format' "$__google__sheets__formatting__cell__format" '.fields' "$__google__sheets__formatting__cell__fields")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_number_format "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_bold "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_wrap "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_background "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_horizontal "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__cell__cell="$(__google__sheets__formatting__with_vertical "$__google__sheets__formatting__cell__cell" "$1")"
  __google__sheets__formatting__masked "$__google__sheets__formatting__cell__cell"
}

: <<'PUB_FUN'
Prints the look format $1 names as Google's CellFormat alone, for a rule
or a request that takes one without a mask; a format naming nothing
prints an empty struct.

    google__sheets__cell_format "$(@obj '.bold' true '.background' '#e8f5e9')"  ->  {"textFormat":{"bold":true},"backgroundColor":{"red":0.91,"green":0.961,"blue":0.914}}
PUB_FUN
google__sheets__cell_format() {
  __google__sheets__cell_format__cell="$(__google__sheets__formatting__cell "$1")"
  @get "$__google__sheets__cell_format__cell" '.format'
}

: <<'FUN'
Sends the repeatCell request that gives every cell of A1 range $2 in
spreadsheet $1 the userEnteredFormat $3 under fields mask $4, as the
account in options $5.
FUN
__google__sheets__formatting__repeat() {
  __google__sheets__formatting__repeat__grid="$(google__sheets__grid_range "$1" "$2" "$5")" || return 1
  __google__sheets__formatting__repeat__request="$(@obj \
    '.repeatCell.range' "$__google__sheets__formatting__repeat__grid" \
    '.repeatCell.cell.userEnteredFormat' "$3" \
    '.repeatCell.fields' "$4"
  )"
  google__sheets__update "$1" "$__google__sheets__formatting__repeat__request" "$5" > /dev/null
}

: <<'PUB_FUN'
Gives A1 range $2 in spreadsheet $1 the look format $3 names as the
account in options $4, and leaves what it does not name alone. A format
naming nothing is refused, since it would change nothing.

    google__sheets__format_range 1OtM "'Roles'!I2:L200" "$(@obj '.number_format' '$#,##0' '.number_type' CURRENCY)" "$opts"
    google__sheets__format_range 1OtM "'Roles'!A1:Y1" "$(@obj '.bold' true '.wrap' true '.background' '#e8eaed')" "$opts"
PUB_FUN
google__sheets__format_range() {
  __google__sheets__format_range__cell="$(__google__sheets__formatting__cell "$3")"
  @let "$__google__sheets__format_range__cell" __google__sheets__format_range__ fields format
  if ! @defined "$__google__sheets__format_range__fields"; then
    error "sheets: the format names nothing to set"
    return 1
  fi
  __google__sheets__formatting__repeat "$1" "$2" "$__google__sheets__format_range__format" "$__google__sheets__format_range__fields" "$4"
  __google__sheets__format_range__status=$?
  @unlet __google__sheets__format_range__ fields format
  return "$__google__sheets__format_range__status"
}

: <<'PUB_FUN'
Takes every look off A1 range $2 in spreadsheet $1 as the account in
options $3, back to the sheet's default: the inverse of every format.

    google__sheets__clear_format 1OtM "'Roles'!A1:Y1" "$opts"
PUB_FUN
google__sheets__clear_format() {
  __google__sheets__formatting__repeat "$1" "$2" "$(@obj)" userEnteredFormat "$3"
}

: <<'PUB_FUN'
Styles the header row of tab $2 in spreadsheet $1 as the account in
options $3 the way every tracker wants it: bold, filled, wrapped, and
frozen, the tab's frozen columns kept as they are.

    google__sheets__style_header 1OtM Roles "$opts"
PUB_FUN
google__sheets__style_header() {
  __google__sheets__style_header__format="$(@obj '.bold' true '.wrap' true '.background' "$__google__sheets__formatting__HEADER_FILL")"
  google__sheets__format_range "$1" "$(google__sheets__a1 "$2" 1:1)" "$__google__sheets__style_header__format" "$3" || return 1
  __google__sheets__style_header__tab="$(google__sheets__get_tab "$1" "$2" "$3")" || return 1
  google__sheets__freeze "$1" "$2" 1 "$(@get "$__google__sheets__style_header__tab" '.frozenColumns')" "$3"
}
