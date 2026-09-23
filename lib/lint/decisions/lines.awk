# The classification of a record's lines the lib/lint/decisions programs
# share. Every program lint__decisions__awk runs loads this file, so what one
# program leaves alone as a fenced example is what another does.

# True when line opens or closes a fenced block. A caller toggles its own
# fence state on it.
function is_fence(line) {
  return line ~ /^[[:space:]]*```/
}
