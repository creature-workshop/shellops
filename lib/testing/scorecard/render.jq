# A scorecard struct as the finished human report, one raw multi-line string
# (run with -r). The shell logs it in a single call, so this pass is the whole
# renderer.
#
# Input: the scorecard (configured true; the unconfigured notice stays in
#        shell).
# Args:  --arg ratio   the rendered selection ratio ("" when no rollout)
#        --arg saved   the rendered time saved ("" when no rollout)
#        --arg streak  the rendered clean streak ("" when no rollout)
#
# The rollout displays arrive pre-rendered because their arithmetic and
# wording are testing__metrics__ratio_display / testing__metrics__minutes_display /
# testing__metrics__streak_display's -- the report must show the same figures
# every other consumer of those helpers shows, so it does not re-derive them
# here.

# An object as space-separated "key=value" pairs, for the count rollups in
# the area and unmapped lines.
def pairs:
  to_entries | map("\(.key)=\(.value)") | join(" ");

# The share of an area's tests its importers brought, or nothing when none.
def importer_note:
  if (.importer_tests // 0) > 0 then " (\(.importer_tests) from importers)" else "" end;

# One area row as its report line.
def area_line:
  (.tests // {}) as $tests
  | "  \(.name)  tests: \(if $tests == {} then "none" else $tests | pairs end)"
    + importer_note
    + (if .full_suite // false then " [full_suite]" else "" end)
    + (if .inert // false then " [inert]"
       elif (.total // 0) == 0 and ((.full_suite // false) | not) and ((.paths // []) != []) then " [untested]"
       else "" end);

# The unmapped files as one summary line, or no line when there are none.
def unmapped_lines:
  (.files // []) as $files
  | if $files == [] then []
    else [ "  unmapped files (\($files | length)): \(.top_level // {} | pairs)" ]
    end;

def missing_line:
  "  missing area path: \(.area): \(.path)";

def dead_line:
  "  dead test entry: \(.area)/\(.suite): \(.entry)";

# The untested areas as one line, or no line when there are none.
def untested_lines:
  if . == [] then []
  else [ "  untested areas (\(length)): \(join(" "))" ]
  end;

# One undeclared directory as a line. Advisory: the verdict does not read it,
# so the line says so.
def undeclared_line:
  "  undeclared directory (advisory): \(.path) falls to \(.area)";

# One trace gap as a line. Advisory: the verdict does not read it, so the
# line says so.
def trace_gap_line:
  "  trace gap (advisory): \(.file) falls to \(.area), read by \(.tests | length) test(s) a change there would not select";

# One suite seen reaching out of tree unmarked as a line. Advisory: the
# verdict does not read it, so the line says so.
def reach_gap_line:
  "  reaching out of tree (advisory): suite \(.suite) is not marked out_of_tree, and \(.tests | length) test(s) reached an address or a program the trace cannot follow";

# One suite's orphans ({key, value}) as a line.
def orphans_line:
  "  orphan tests (\(.key), \(.value | length)): \(.value | join(" "))";

# The rollout block's lines, closed by the blank line before the verdict.
def rollout_lines:
  if . == null or . == {} then [ "rollout: no runs recorded yet", "" ]
  else
    [ "rollout (\(.runs) runs: \(.selected_runs) selected, \(.full_suite_runs) full suite):",
      "  selection ratio: \($ratio)",
      "  time saved: \($saved)",
      "  flaky tests (passed on retry): \(.flaky_tests // 0)",
      "  confidence: \($streak)",
      "  narrowed & inert runs without a verdict: \(.unverdicted_runs // 0)",
      "" ]
  end;

def ready_line:
  if .summary.ready == true then "ready: yes" else "ready: no" end;

# The report as lines, section by section.
def lines:
  [ "testing scorecard",
    "",
    "areas (\(.summary.areas)):" ]
  + (.areas | map(area_line))
  + [ "", "gaps:" ]
  + (.gaps.unmapped | unmapped_lines)
  + (.gaps.missing_paths | map(missing_line))
  + (.gaps.dead_tests | map(dead_line))
  + (.gaps.orphans | to_entries | map(orphans_line))
  + (.gaps.untested_areas // [] | untested_lines)
  + (.gaps.undeclared_dirs // [] | map(undeclared_line))
  + (.gaps.trace_gaps // [] | map(trace_gap_line))
  + (.gaps.reach_gaps // [] | map(reach_gap_line))
  + [ "" ]
  + (.rollout | rollout_lines)
  + [ ready_line ];

lines | join("\n")
