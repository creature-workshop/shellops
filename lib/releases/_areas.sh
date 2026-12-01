#!/bin/sh

import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The areas a release touched, as the table the release notes show. Reached
through lib/releases/api.sh.
FRAGMENT

# CONST: What a label starts with when it names an area.
__releases__areas__PREFIX='area/'

: <<'PUB_FUN'
Answers in the variable <result> with a table of the areas that the reviews
in the struct array <reviews> touched, as a tree in alphabetical order. An
area is a label that starts with area/, and its name is a path:
area/lib.forge is forge under lib. The answer is empty when no review has an
area label. The table ends with a totals row that counts every review.

  releases__areas__tree tree '[{"review_number":"745","labels":["area/cli","area/lib.forge"]},
                               {"review_number":"746","labels":["area/lib.forge","type/fix"]}]'
    ->  tree is:
        Area         MRs    Heatmap
        ----------------------------------------
        cli          1      ██████████░░░░░░░░░░
        lib          2      ████████████████████
        └── forge    2      ████████████████████
        ----------------------------------------
        Total        2      ████████████████████
        ----------------------------------------

Usage: releases__areas__tree <result> <reviews>
PUB_FUN
releases__areas__tree() {
  @map __releases__areas__tree__lines __releases__areas__review_line "$2"
  forge__review_noun __releases__areas__tree__noun || return 1

  __releases__areas__tree__text="$(
    @println "$__releases__areas__tree__lines" \
      | LC_ALL=C awk \
        -v area_prefix="$__releases__areas__PREFIX" \
        -v review_noun="$__releases__areas__tree__noun" \
        -f "$SHELLOPS_DIR/lib/releases/area_tree.awk"
  )" || return 1
  @copy "$1" "$__releases__areas__tree__text"
}

: <<'FUN'
@map callback: assigns to the variable $1 the review $2 as one line of text,
its number and then its labels, with a space between them.

  {"review_number":"745","labels":["area/cli","type/fix"]}  ->  "745 area/cli type/fix"
FUN
__releases__areas__review_line() {
  @arr __releases__areas__review_line__no_labels
  @get __releases__areas__review_line__number "$2" '.review_number' ''
  @get __releases__areas__review_line__labels "$2" '.labels' "$__releases__areas__review_line__no_labels"

  @join __releases__areas__review_line__text "$__releases__areas__review_line__labels" ' '
  @wrap "$1" "$__releases__areas__review_line__number $__releases__areas__review_line__text"
}
