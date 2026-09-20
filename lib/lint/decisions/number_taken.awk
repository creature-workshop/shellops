# Reports every decision record whose number another record already carries.
#
# Reads tab-separated lines on stdin. "taken<TAB><name>" names a record file
# that holds its number; "file<TAB><path>" names a file under check, read only
# when it sits in the folder the variable `folder` names. A finding is printed
# for each checked file whose number a taken name of a different spelling also
# carries, as "<path>:1: <why>". Exits 1 when there is a finding.

function base_name(path, __parts, __count) {
  __count = split(path, __parts, "/")
  return __parts[__count]
}

function number_of(name) {
  if (match(name, /^[0-9]+-/)) {
    return substr(name, 1, RLENGTH - 1)
  }
  return ""
}

function holder_other_than(name, number, __i) {
  for (__i = 1; __i <= holders[number]; __i++) {
    if (holder[number, __i] != name) {
      return holder[number, __i]
    }
  }
  return ""
}

function record_taken(name, __number) {
  __number = number_of(name)
  if (__number == "") {
    return
  }
  holder[__number, ++holders[__number]] = name
}

function in_folder(path) {
  return index(path, folder "/") == 1 || index(path, "/" folder "/") > 0
}

function record_checked(path) {
  if (in_folder(path)) {
    checked[++checked_count] = path
  }
}

function report(path, __name, __number, __other) {
  __name = base_name(path)
  __number = number_of(__name)
  if (__number == "") {
    return
  }

  __other = holder_other_than(__name, __number)
  if (__other != "") {
    printf "%s:1: number %s is taken by %s\n", path, __number, __other
    found = 1
  }
}

BEGIN { FS = "\t" }

$1 == "taken" { record_taken(base_name($2)) }
$1 == "file"  { record_checked($2) }

END {
  for (i = 1; i <= checked_count; i++) {
    report(checked[i])
  }
  exit found
}
