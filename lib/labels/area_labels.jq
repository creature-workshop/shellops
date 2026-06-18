# The area/* label names from a forge labels-list response. Used by the reconcile
# to tell which computed area labels are already established on the project --
# unestablished ones fall back to area/new rather than silently no-op'ing on
# apply. Defensive against a non-array (error/forbidden) body: yields [] so a
# failed read degrades to "nothing established" (more area/new), never a crash.
[ (if type == "array" then .[] else empty end)
  | .name? // empty
  | select(startswith("area/")) ]
