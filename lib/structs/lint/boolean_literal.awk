# Detector for the structs-lint scanners, loaded after booleans.awk. Rejects a
# comment-stripped line that prints a bare true or false -- `printf 'true\n'`,
# `echo false`, `printf '%s\n' true` -- anywhere but at the start of an
# if/else branch body, which boolean_branch.awk reports as one predicate.
function lint_is_violation(line, __hit) {
  if (FNR == 1) {
    reset_booleans()
  }
  __hit = (spells_boolean(line) && !in_branch_body(line))
  remember_line(line)
  return __hit
}
