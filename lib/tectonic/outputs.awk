# Print the name of every output that a Tectonic.toml declares, one on a
# line. An output is an [[output]] table, and its name is the name key in it.

function main(line) {
  if (opens_table(line)) {
    in_output = opens_output(line)
    return
  }
  if (in_output && assigns_name(line)) {
    print assigned_string(line)
  }
}

function opens_table(line) {
  return line ~ /^[[:space:]]*\[/
}

function opens_output(line) {
  return line ~ /^[[:space:]]*\[\[output\]\][[:space:]]*(#.*)?$/
}

function assigns_name(line) {
  return line ~ /^[[:space:]]*name[[:space:]]*=[[:space:]]*"/
}

function assigned_string(line, __value) {
  __value = line
  sub(/^[^=]*=[[:space:]]*"/, "", __value)
  sub(/".*$/, "", __value)
  return __value
}

{ main($0) }
