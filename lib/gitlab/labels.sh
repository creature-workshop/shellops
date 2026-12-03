#!/bin/sh

:<<'FRAGMENT'
Label payloads for GitLab, and the create that treats a name already on the
project as success.
FRAGMENT

__gitlab__normalize_label_body() {
  @let "$1" __gitlab__normalize_label_body__ name color description
  __gitlab__normalize_label_body__name_key="${2:-name}"

  if @defined "$__gitlab__normalize_label_body__color"; then
    case "$__gitlab__normalize_label_body__color" in
      "#"*) ;;
      *) __gitlab__normalize_label_body__color="#${__gitlab__normalize_label_body__color}" ;;
    esac
  fi

  @obj __gitlab__normalize_label_body__payload \
    ".$__gitlab__normalize_label_body__name_key" "$__gitlab__normalize_label_body__name" \
    '.color'       "$__gitlab__normalize_label_body__color" \
    '.description' "$__gitlab__normalize_label_body__description"

  # A field with no value is left out, so an edit never blanks a field it was not given.
  @filter __gitlab__normalize_label_body__given "$__gitlab__normalize_label_body__payload" forge__base__member_is_set
  @dump __gitlab__normalize_label_body__out "$__gitlab__normalize_label_body__given"
  println "$__gitlab__normalize_label_body__out"
  @unlet __gitlab__normalize_label_body__ name color description
}

:<<'FUN'
The body of a label change: add_labels and remove_labels as the comma-separated
lists GitLab reads, each present only when it names something.

  __gitlab__label_change_body '["role/platform"]' '[]'  ->  {"add_labels":"role/platform"}
FUN
__gitlab__label_change_body() {
  @obj __gitlab__label_change_body__out
  @join __gitlab__label_change_body__add "$1" ","
  @join __gitlab__label_change_body__remove "$2" ","

  if @defined "$__gitlab__label_change_body__add"; then
    @set __gitlab__label_change_body__out "$__gitlab__label_change_body__out" '.add_labels' "$__gitlab__label_change_body__add"
  fi
  if @defined "$__gitlab__label_change_body__remove"; then
    @set __gitlab__label_change_body__out "$__gitlab__label_change_body__out" '.remove_labels' "$__gitlab__label_change_body__remove"
  fi

  println "$__gitlab__label_change_body__out"
}

:<<'CONST'
The scheduler's landing mark: the label it sets on a merge request before it
creates the landing run. The pipeline rules under .gitlab-ci read the same
label, so a job's rules and the stale guard agree on which run is landing.
CONST
__gitlab__LANDING_LABEL="scheduler/next-merge"

:<<'FUN'
@any predicate: succeeds when the wrapped label $1 is the landing mark.

  @any __gitlab__is_landing_label '["type/fix","scheduler/next-merge"]'  ->  true
FUN
__gitlab__is_landing_label() {
  @unwrap __gitlab__is_landing_label__name "$1"
  [ "$__gitlab__is_landing_label__name" = "$__gitlab__LANDING_LABEL" ]
}

:<<'FUN'
Writes true into the variable named $1 when HTTP status $2 is 409, the
status GitLab uses when a label name is already on the project, and false
for any other status.
FUN
__gitlab__label_name_taken() {
  @succeeds "$1" [ "$2" = 409 ]
}

:<<'FUN'
Posts label body $2 to endpoint $1 with HTTP options $3. Prints the created
label when GitLab accepts the create. A name already on the project is
success and prints nothing. Any other refusal is printed, and the call
returns 1.
FUN
__gitlab__post_new_label() {
  __gitlab__post_new_label__out="$(mktemp)"
  __gitlab__post_new_label__err="$(mktemp)"

  if __gitlab__post_new_label__send "$1" "$2" "$3"; then
    __gitlab__post_new_label__created
    __gitlab__post_new_label__clear
    return 0
  fi

  __gitlab__post_new_label__status="$(http__last_status)"
  __gitlab__label_name_taken __gitlab__post_new_label__taken "$__gitlab__post_new_label__status"
  if @is_true "$__gitlab__post_new_label__taken"; then
    __gitlab__post_new_label__clear
    return 0
  fi

  __gitlab__post_new_label__refused
  __gitlab__post_new_label__clear
  return 1
}

:<<'FUN'
Sends the label create. $1 is the endpoint, $2 the body and $3 the HTTP
options. The response and the refusal go to the files this post opened.
FUN
__gitlab__post_new_label__send() {
  http__post "$1" "$2" "$3" \
    > "$__gitlab__post_new_label__out" \
    2> "$__gitlab__post_new_label__err"
}

:<<'FUN'
Prints the label GitLab created.
FUN
__gitlab__post_new_label__created() {
  cat "$__gitlab__post_new_label__out"
}

:<<'FUN'
Prints the refusal from the create.
FUN
__gitlab__post_new_label__refused() {
  cat "$__gitlab__post_new_label__err" >&2
}

:<<'FUN'
Removes the files this post opened for the response and the refusal.
FUN
__gitlab__post_new_label__clear() {
  rm -f "$__gitlab__post_new_label__out" "$__gitlab__post_new_label__err"
}
