# The q a Drive listing carries, composed from named criteria: every one
# given becomes a clause, the clauses joined with and. A value is quoted
# with its backslashes and apostrophes escaped, the way Drive's grammar
# reads them. Trashed files are left out unless trashed is asked for.
#
#   {"name":"Job Targets (BIZ-29)","parent":"1M3D"}  ->  name = 'Job Targets (BIZ-29)' and '1M3D' in parents and trashed = false
#   {"name_contains":"Q3 '26","trashed":true}        ->  name contains 'Q3 \'26' and trashed = true

# A value as the grammar quotes it.
def quoted:
  tostring
  | gsub("\\\\"; "\\\\")
  | gsub("'"; "\\'")
  | "'" + . + "'";

# The clause a criterion makes, or nothing when it was not given.
def clause($key; $spell):
  if .[$key] != null then $spell else empty end;

[
  clause("name"; "name = " + (.name | quoted)),
  clause("name_contains"; "name contains " + (.name_contains | quoted)),
  clause("mime_type"; "mimeType = " + (.mime_type | quoted)),
  clause("parent"; (.parent | quoted) + " in parents"),
  clause("modified_after"; "modifiedTime > " + (.modified_after | quoted)),
  clause("full_text"; "fullText contains " + (.full_text | quoted)),
  "trashed = " + (if .trashed == true then "true" else "false" end)
]
| join(" and ")
