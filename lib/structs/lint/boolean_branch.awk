# Detector for the structs-lint scanners, loaded after booleans.awk. Rejects an
# `if` whose then or else branch begins by printing a bare true or false: a
# predicate spelled by hand, where @succeeds <condition> belongs. The finding
# is anchored to the `if` line (violation_line / violation_text, read by
# boundary_scan.awk), so a five-line if/else is reported once, at the line the
# rewrite replaces.
function lint_is_violation(line, __hit) {
  if (FNR == 1) {
    reset_booleans()
  }
  __hit = 0
  if (spells_boolean(line) && in_branch_body(line)) {
    __hit = anchor_to_head(line)
  }
  remember_line(line)
  return __hit
}

# Anchors the finding at the `if` the body on LINE belongs to: LINE itself
# when it opens the if, else the innermost open one. Returns 0 when that if
# has already been reported, so its else branch does not report it again.
function anchor_to_head(line, __line, __text) {
  if (heads_if(line) || depth == 0) {
    __line = FNR
    __text = line
  } else {
    __line = head_line[depth]
    __text = head_text[depth]
  }
  if (flagged_head == __line) {
    return 0
  }
  flagged_head = __line
  violation_line = __line
  violation_text = __text
  return 1
}
