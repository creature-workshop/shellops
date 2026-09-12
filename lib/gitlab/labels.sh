#!/bin/sh

:<<'DOC'
Label payloads for GitLab: the body a label is created or edited with, and the add/remove body a review's labels change through.
DOC

__gitlab_api__normalize_label_body() {
  __gitlab_api__normalize_label_body__name="$(@get "$1" '.name' '')"
  __gitlab_api__normalize_label_body__color="$(@get "$1" '.color' '')"
  __gitlab_api__normalize_label_body__description="$(@get "$1" '.description' '')"

  if @defined "$__gitlab_api__normalize_label_body__color"; then
    case "$__gitlab_api__normalize_label_body__color" in
      "#"*) ;;
      *) __gitlab_api__normalize_label_body__color="#${__gitlab_api__normalize_label_body__color}" ;;
    esac
  fi

  __gitlab_api__normalize_label_body__payload="$(@obj \
    '.name'        "$__gitlab_api__normalize_label_body__name" \
    '.color'       "$__gitlab_api__normalize_label_body__color" \
    '.description' "$__gitlab_api__normalize_label_body__description"
  )"

  # Strip empties so PATCH-like partial updates don't clobber unset fields.
  @dump "$__gitlab_api__normalize_label_body__payload" 'with_entries(select(.value != "" and .value != null))'
}

:<<'DOC'
The body of a label change: add_labels and remove_labels as the comma-separated
lists GitLab reads, each present only when it names something.

  __gitlab_api__label_change_body '["role/platform"]' '[]'  ->  {"add_labels":"role/platform"}
DOC
__gitlab_api__label_change_body() {
  __gitlab_api__label_change_body__out="$(@obj)"
  __gitlab_api__label_change_body__add="$(@join "$1" ",")"
  __gitlab_api__label_change_body__remove="$(@join "$2" ",")"

  if @defined "$__gitlab_api__label_change_body__add"; then
    __gitlab_api__label_change_body__out="$(
      @set "$__gitlab_api__label_change_body__out" '.add_labels' "$__gitlab_api__label_change_body__add"
    )"
  fi
  if @defined "$__gitlab_api__label_change_body__remove"; then
    __gitlab_api__label_change_body__out="$(
      @set "$__gitlab_api__label_change_body__out" '.remove_labels' "$__gitlab_api__label_change_body__remove"
    )"
  fi

  printf '%s\n' "$__gitlab_api__label_change_body__out"
}
