#!/bin/sh

:<<'FRAGMENT'
The bodies GitHub's review and label calls send.
FRAGMENT

:<<'FUN'
A label as GitHub takes it: name, color and description, the color without
the leading hash the label sets carry and kept a string where its digits would
read as a number, and an empty field left out so an edit never blanks what it
was not given. GitHub renames through new_name, so on an edit the name travels
under that key.

  __github_api__label_body '{"name":"type/fix","color":"#447755"}'  ->  {"name":"type/fix","color":"447755"}
FUN
__github_api__label_body() {
  @let "$1" __github_api__label_body__ name color description
  __github_api__label_body__color="${__github_api__label_body__color#\#}"
  __github_api__label_body__name_key="${2:-name}"

  @dump "$(@obj \
    ".$__github_api__label_body__name_key" "$__github_api__label_body__name" \
    '.color'       "$(@encode_string "$__github_api__label_body__color")" \
    '.description' "$__github_api__label_body__description"
  )" 'with_entries(select(.value != "" and .value != null))'
  __github_api__label_body__status=$?
  @unlet __github_api__label_body__ name color description
  return "$__github_api__label_body__status"
}

:<<'FUN'
The body that opens a pull request: title, head, base and body, an empty one
left out. Assignees and labels are not GitHub's to take here; they go to the
issue afterwards (__github_api__issue_update_body).
FUN
__github_api__pull_request_body() {
  @dump "$1" '{title,head,base,body} | with_entries(select(.value != "" and .value != null))'
}

:<<'FUN'
The assignees and labels a caller asked for on a new pull request, as the
issue update GitHub takes them through; empty when it asked for none.
FUN
__github_api__issue_update_body() {
  @dump "$1" '{assignees,labels} | with_entries(select(.value != null and .value != "" and .value != []))'
}

:<<'FUN'
The title and body a caller asked to change, an empty one left out so a PATCH
never blanks a field it was not given.
FUN
__github_api__pull_request_update_body() {
  @dump "$1" '{title,body} | with_entries(select(.value != "" and .value != null))'
}

:<<'FUN'
The name of the label .label_id names, read from the repository's labels,
since GitHub addresses a label by name. Fails when no label carries the id.

Usage: __github_api__label_name_of "$label_options"
FUN
__github_api__label_name_of() {
  @let "$1" __github_api__label_name_of__ label_id owner repo
  __github_api__label_name_of__labels="$(github_list_labels "$1")" || return 1
  __github_api__label_name_of__name="$(@jq "$__github_api__JQ_DIR/label_name_of.jq" "$__github_api__label_name_of__labels" -r --arg id "$__github_api__label_name_of__label_id")"
  if ! @defined "$__github_api__label_name_of__name"; then
    error "No label with id $__github_api__label_name_of__label_id on $__github_api__label_name_of__owner/$__github_api__label_name_of__repo"
    return 1
  fi

  @unlet __github_api__label_name_of__ label_id owner repo
  printf '%s\n' "$__github_api__label_name_of__name"
}

:<<'FUN'
Removes one label from a pull request; @foreach hands the name over still
JSON-encoded.

Usage: __github_api__remove_review_label '"role/ktlo"' "$options" "$http_opts"
FUN
__github_api__remove_review_label() {
  __github_api__remove_review_label__options="$(@set "$2" '.label_name' "$(@unwrap "$1")")"
  http_delete \
    "$(__github_api__render_endpoint "$__github_api__ISSUE_LABEL_ENDPOINT" "$__github_api__remove_review_label__options")" \
    "$3" > /dev/null
}
