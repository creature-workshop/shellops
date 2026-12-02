#!/bin/sh

import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
The areas a release touched, as the table the release notes show. Reached
through lib/releases/api.sh.
FRAGMENT

# CONST: What a label starts with when it names an area.
__releases__areas__PREFIX='area/'

# CONST: The awk rules that say which areas a file belongs to.
__releases__areas__RULES="$SHELLOPS_DIR/lib/testing/testing.awk"

: <<'PUB_FUN'
Writes into the variable <result> a table of the areas that the reviews in
<reviews> touched, as a tree with the areas that changed most first. A row
has the reviews that touched the area, the lines added and removed in it,
and a bar for its share of all the changed lines. An area is a label that
starts with area/, and its name is a path: area/lib.forge is forge under
lib. The table is empty when no review has an area label.

  releases__areas__tree tree \
    '[{"review_number":"745","labels":["area/cli","area/lib.forge"]},
      {"review_number":"746","labels":["area/lib.forge","type/fix"]}]' \
    '{"cli":{"paths":["cli"]},"lib.forge":{"paths":["lib/forge"]}}' \
    "$changed_lines"
    ->  tree is, when the changed lines are 4 0 cli/promote,
        12 3 lib/forge/api.sh and 1 1 README.md:
        Area         MRs    Changes    Heatmap
        ---------------------------------------------------
        lib            2    +12  -3    ██████████████░░░░░░
        └── forge      2    +12  -3    ██████████████░░░░░░
        cli            1     +4  -0    ████░░░░░░░░░░░░░░░░
        ---------------------------------------------------
        Total          2    +17  -4    ████████████████████
        ---------------------------------------------------

args:
  $1  The name of the variable that receives the table
  $2  The reviews ([{review_number, labels}])
  $3  The areas of the repository (from areas__compute_areas)
  $4  The lines the release changed (from git__changed_lines)

Usage: releases__areas__tree <result> <reviews> <areas> <changed_lines>
PUB_FUN
releases__areas__tree() {
  @map __releases__areas__tree__reviews __releases__areas__review_line "$2"
  __releases__areas__change_lines __releases__areas__tree__changes "$3" "$4" || return 1
  @concat __releases__areas__tree__lines "$__releases__areas__tree__reviews" "$__releases__areas__tree__changes"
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
@map callback: assigns to the variable $1 the review $2 as one line of text:
the word review, its number and then its labels, with a space between them.

  {"review_number":"745","labels":["area/cli","type/fix"]}  ->  "review 745 area/cli type/fix"
FUN
__releases__areas__review_line() {
  @arr __releases__areas__review_line__no_labels
  @get __releases__areas__review_line__number "$2" '.review_number' ''
  @get __releases__areas__review_line__labels "$2" '.labels' "$__releases__areas__review_line__no_labels"

  @join __releases__areas__review_line__text "$__releases__areas__review_line__labels" ' '
  @wrap "$1" "review $__releases__areas__review_line__number $__releases__areas__review_line__text"
}

: <<'FUN'
Writes into the variable $1 one line of text for each line of $3, the lines
git__changed_lines gives: the word change, the lines added, the lines
removed, and the areas of $2 that the file belongs to.

  "12<TAB>3<TAB>lib/forge/api.sh"  ->  "change 12 3 lib.forge"
FUN
__releases__areas__change_lines() {
  @split __releases__areas__change_lines__files "$3"
  @run_awk "$1" \
    "$SHELLOPS_DIR/lib/releases/area_changes.awk" \
    "$2" \
    --load "$__releases__areas__RULES" \
    --with "$__releases__areas__change_lines__files"
}
