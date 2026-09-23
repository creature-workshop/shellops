# Prints one finding per table file beside a decision record that the record
# does not reference, per link in the record to a table file that is not
# there or whose text is not "Table <k>: " and the table's title, and per
# Markdown table the record keeps in a fenced block. Reads the record's table
# files first and the record last, the record's path being in the variable
# `record` whether or not the file exists. Exits 1 when there is a finding.
# Loaded after lines.awk.
#
#     adrs/000007-fragments/tables/kinds.md, titled "The kinds of change", and
#     adrs/000007-fragments/adr.md, which never links it
#       ->  adrs/000007-fragments/adr.md:1: the record references its table: [Table <k>: The kinds of change](tables/kinds.md)

function main(line) {
  if (FILENAME != record) {
    note_table(line)
    return
  }
  if (is_fence(line)) {
    fenced = !fenced
    fence_reported = 0
    return
  }
  if (fenced) {
    report_fenced_table(line)
    return
  }
  report_links(line)
}

function verdict(__i) {
  for (__i = 1; __i <= count; __i++) {
    report_unreferenced(keys[__i])
  }
  return found
}

function basename(path, __parts, __count) {
  __count = split(path, __parts, "/")
  return __parts[__count]
}

function note_table(line, __key) {
  if (FNR != 1) {
    return
  }
  __key = "tables/" basename(FILENAME)
  keys[++count] = __key
  title[__key] = substr(line, 3)
}

function is_separator_row(line) {
  return line ~ /^[[:space:]]*\|([[:space:]]*:?-+:?[[:space:]]*\|)+[[:space:]]*$/
}

# True when TEXT holds a link to a table file, [Table <k>: <title>](tables/<name>.md);
# RSTART and RLENGTH then say where.
function has_table_link(text) {
  return match(text, /\[Table [0-9]+: [^]]+\]\(tables\/[^)]+\)/)
}

function link_target(link, __at) {
  __at = index(link, "](")
  return substr(link, __at + 2, length(link) - __at - 2)
}

function link_number(link) {
  match(link, /[0-9]+/)
  return substr(link, RSTART, RLENGTH)
}

function link_title(link, __text) {
  __text = substr(link, 2, index(link, "](") - 2)
  sub(/^Table [0-9]+: /, "", __text)
  return __text
}

function report(line_number, why) {
  printf "%s:%s: %s\n", record, line_number, why
  found = 1
}

function report_links(line, __rest, __link) {
  __rest = line
  while (has_table_link(__rest)) {
    __link = substr(__rest, RSTART, RLENGTH)
    report_link(__link)
    __rest = substr(__rest, RSTART + RLENGTH)
  }
}

function report_link(link, __target) {
  __target = link_target(link)
  if (!(__target in title)) {
    report(FNR, "no table is at " __target)
    return
  }
  seen[__target] = 1
  if (link_title(link) != title[__target]) {
    report(FNR, "the link's text is the table's title: [Table " link_number(link) ": " title[__target] "](" __target ")")
  }
}

function report_fenced_table(line) {
  if (fence_reported || !is_separator_row(line)) {
    return
  }
  report(FNR, "a table is a figure: move it to tables/<name>.md and reference it as [Table <k>: <title>](tables/<name>.md)")
  fence_reported = 1
}

function report_unreferenced(key) {
  if (key in seen) {
    return
  }
  report(1, "the record references its table: [Table <k>: " title[key] "](" key ")")
}

    { main($0) }
END { exit verdict() }
