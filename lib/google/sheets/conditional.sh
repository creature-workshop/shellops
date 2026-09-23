#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/formatting.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets conditional formats: a rule that colours cells by their value.

A rule names one test, the same tests a filter criterion takes plus a
formula (=$W2="Applied", written for the range's first row), and the
look the cells take when it holds, in the words a cell format takes:
bold, background, and the rest. Google keeps a tab's rules in an ordered
list and addresses each by its index, which shifts when one before it
goes; so an add lands at the end unless the options say where, a delete
prints the rules left as they now stand, and a caller never trusts an
index it read before a change.
FRAGMENT

__google__sheets__conditional__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'FUN'
Prints the rules of tab $2, its sheetId, in spreadsheet $1 as the
account in options $3, each with its index.
FUN
__google__sheets__conditional__rules() {
  __google__sheets__conditional__rules__fields="$(google__fields "$__google__sheets__conditional__DIR/conditional.fields")"
  __google__sheets__conditional__rules__opts="$(@set "$3" '.fields' "$__google__sheets__conditional__rules__fields")"
  __google__sheets__conditional__rules__spreadsheet="$(google__sheets__get "$1" "$__google__sheets__conditional__rules__opts")" || return 1
  @jq "$__google__sheets__conditional__DIR/conditional.jq" "$__google__sheets__conditional__rules__spreadsheet" -c --argjson sheet_id "$2"
}

: <<'PUB_FUN'
Prints the conditional-format rules of the tab titled $2 in spreadsheet
$1 as the account in options $3, in the order they apply, each with the
index Google addresses it by.

    google__sheets__list_conditional_formats 1OtM Roles "$opts"  ->  [{"index":0,"ranges":[{…}],"booleanRule":{"condition":{…},"format":{…}}}]
PUB_FUN
google__sheets__list_conditional_formats() {
  __google__sheets__list_conditional_formats__id="$(google__sheets__tab_id "$1" "$2" "$3")" || return 1
  __google__sheets__conditional__rules "$1" "$__google__sheets__list_conditional_formats__id" "$3"
}

: <<'FUN'
Prints the rule Google takes for rule $2 over grid range $1: the range,
the condition the rule's test names, and the look it applies. A rule
naming no look is refused, since it would show nothing.

    __google__sheets__conditional__rule "$grid" "$(@obj '.formula' '=$W2="Applied"' '.background' '#e8f5e9')"  ->  {"ranges":[{…}],"booleanRule":{"condition":{"type":"CUSTOM_FORMULA",…},"format":{"backgroundColor":{…}}}}
FUN
__google__sheets__conditional__rule() {
  __google__sheets__conditional__rule__condition="$(@jq "$__google__sheets__conditional__DIR/rule_condition.jq" "$2" -c -L "$__google__sheets__conditional__DIR")" || return 1
  __google__sheets__conditional__rule__format="$(google__sheets__cell_format "$2")"
  if [ "$(@compact "$__google__sheets__conditional__rule__format")" = "$(@compact "$(@obj)")" ]; then
    error "sheets: the rule names no look to apply"
    return 1
  fi
  __google__sheets__conditional__rule__ranges="$(@arr "$1")"
  @obj \
    '.ranges' "$__google__sheets__conditional__rule__ranges" \
    '.booleanRule.condition' "$__google__sheets__conditional__rule__condition" \
    '.booleanRule.format' "$__google__sheets__conditional__rule__format"
}

: <<'FUN'
Prints the index a new rule for the tab grid range $2 sits on takes in
spreadsheet $1 as the account in options $3: the one the options name
under index, else the end of the tab's rules as they now stand.
FUN
__google__sheets__conditional__next_index() {
  __google__sheets__conditional__next_index__named="$(@get "$3" '.index' '')"
  if @defined "$__google__sheets__conditional__next_index__named"; then
    printf '%s\n' "$__google__sheets__conditional__next_index__named"
    return 0
  fi
  __google__sheets__conditional__next_index__sheet="$(@get "$2" '.sheetId')"
  __google__sheets__conditional__next_index__rules="$(__google__sheets__conditional__rules "$1" "$__google__sheets__conditional__next_index__sheet" "$3")" || return 1
  @len "$__google__sheets__conditional__next_index__rules"
}

: <<'PUB_FUN'
Adds rule $3 over A1 range $2 of spreadsheet $1 as the account in
options $4, at the index the options name or after the tab's last rule,
and prints the index it took.

    google__sheets__add_conditional_format 1OtM "'Roles'!A2:Y200" "$(@obj '.formula' '=$W2="Applied"' '.background' '#e8f5e9')" "$opts"  ->  0
PUB_FUN
google__sheets__add_conditional_format() {
  __google__sheets__add_conditional_format__grid="$(google__sheets__grid_range "$1" "$2" "$4")" || return 1
  __google__sheets__add_conditional_format__rule="$(__google__sheets__conditional__rule "$__google__sheets__add_conditional_format__grid" "$3")" || return 1
  __google__sheets__add_conditional_format__index="$(__google__sheets__conditional__next_index "$1" "$__google__sheets__add_conditional_format__grid" "$4")" || return 1
  __google__sheets__add_conditional_format__request="$(@obj \
    '.addConditionalFormatRule.rule' "$__google__sheets__add_conditional_format__rule" \
    '.addConditionalFormatRule.index' "$__google__sheets__add_conditional_format__index"
  )"
  google__sheets__update "$1" "$__google__sheets__add_conditional_format__request" "$4" > /dev/null || return 1
  printf '%s\n' "$__google__sheets__add_conditional_format__index"
}

: <<'PUB_FUN'
Replaces the rule at index $3 of the tab A1 range $2 names in
spreadsheet $1 with rule $4 over that range, as the account in options
$5. Prints nothing.

    google__sheets__update_conditional_format 1OtM "'Roles'!A2:Y200" 0 "$(@obj '.formula' '=$W2="Applied"' '.bold' true)" "$opts"
PUB_FUN
google__sheets__update_conditional_format() {
  __google__sheets__update_conditional_format__grid="$(google__sheets__grid_range "$1" "$2" "$5")" || return 1
  __google__sheets__update_conditional_format__rule="$(__google__sheets__conditional__rule "$__google__sheets__update_conditional_format__grid" "$4")" || return 1
  __google__sheets__update_conditional_format__sheet="$(@get "$__google__sheets__update_conditional_format__grid" '.sheetId')"
  __google__sheets__update_conditional_format__request="$(@obj \
    '.updateConditionalFormatRule.sheetId' "$__google__sheets__update_conditional_format__sheet" \
    '.updateConditionalFormatRule.index' "$3" \
    '.updateConditionalFormatRule.rule' "$__google__sheets__update_conditional_format__rule"
  )"
  google__sheets__update "$1" "$__google__sheets__update_conditional_format__request" "$5" > /dev/null
}

: <<'PUB_FUN'
Deletes the rule at index $3 of the tab titled $2 in spreadsheet $1 as
the account in options $4, and prints the tab's rules as they now stand,
since every index after the one gone has moved up by one.

    google__sheets__delete_conditional_format 1OtM Roles 0 "$opts"  ->  [{"index":0,…}]
PUB_FUN
google__sheets__delete_conditional_format() {
  __google__sheets__delete_conditional_format__id="$(google__sheets__tab_id "$1" "$2" "$4")" || return 1
  __google__sheets__delete_conditional_format__request="$(@obj \
    '.deleteConditionalFormatRule.sheetId' "$__google__sheets__delete_conditional_format__id" \
    '.deleteConditionalFormatRule.index' "$3"
  )"
  google__sheets__update "$1" "$__google__sheets__delete_conditional_format__request" "$4" > /dev/null || return 1
  __google__sheets__conditional__rules "$1" "$__google__sheets__delete_conditional_format__id" "$4"
}
