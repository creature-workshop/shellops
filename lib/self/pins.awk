# The git entries of a lock, one per line, read by nesting with
# lib/self/lock_lines.awk and no JSON reader: every map under
# dependencies.git is one entry, and its scalar members are its fields.
# Each line is the entry's fields separated by "|":
#
#   <name>|<commit>|<scope>|<repository>|<via>|<mount>
#
# A field the entry does not carry is empty. The boot reads the lock this way
# before the structs library has loaded. The input is read to its end.
#
#   awk -f lock_lines.awk -f pins.awk .ops/lock

function emit() {
  print name "|" commit "|" scope "|" repository "|" via "|" mount
  name = ""
}

function begin_entry(line) {
  name = key(line)
  commit = ""
  scope = ""
  repository = ""
  via = ""
  mount = ""
}

function take_field(line, __k) {
  __k = key(line)
  if (__k == "commit") {
    commit = value(line)
  } else if (__k == "scope") {
    scope = value(line)
  } else if (__k == "repository") {
    repository = value(line)
  } else if (__k == "via") {
    via = value(line)
  } else if (__k == "mount") {
    mount = value(line)
  }
}

opens_map($0) {
  if (path() == "dependencies.git") {
    begin_entry($0)
  }
  enter($0)
  next
}

closes_map($0) {
  leave()
  if (name != "" && path() == "dependencies.git") {
    emit()
  }
  next
}

is_member($0) && name != "" && path() == "dependencies.git." name {
  take_field($0)
}
