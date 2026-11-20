#!/bin/sh

: <<'FRAGMENT'
Listing the devices of a macOS machine. The functions here import nothing
and are plain sh, so that xplat__devices__program can send them to a
machine that has no shellops. They read macOS's own reports with plutil,
which ships with macOS.

Nothing here knows a class of device. xplat__devices__darwin__list_class
lists the devices that one entry of classes.yaml describes, and the entry
has four texts:

  source  The report the candidates are in, in three words: the program
          that writes it, system_profiler or ioreg, what the program is
          asked for, a data type or a class of the I/O Registry, and the
          key path of the list of candidates in the report. A * in the
          path is every element of the list there, and a report that is
          the list itself has no path.
  where   What holds for the candidates that are devices of the class:
          pairs of a key and the text the candidate has there, where *
          is any text. It is empty when every candidate is a device.
  id      The keys whose texts, with - between them, are the device's
          id, with a comma between the keys. A key the candidate does not
          have is left out.
  model   The key of the device's model.

A record is one line, with a tab between its fields: the word device, the
OS the device is registered with, the device's class, its id, its model,
and the file that reaches it, which macOS has for no class:

  device	darwin	camera	1452-34068-0001	Example Cam	
  device	darwin	display	4c2d-7cb5-1010101	Example Monitor	
FRAGMENT

: <<'PUB_FUN'
Prints a record for every device of one class, in the order of their ids.
A device that several candidates describe gets one record.

  xplat__devices__darwin__list_class mouse 'ioreg IOHIDDevice' 'PrimaryUsagePage 1 PrimaryUsage 2' 'VendorID,ProductID,SerialNumber' Product
    ->  device	darwin	mouse	1133-49291-0001	Example Mouse	

args:
  $1  The class
  $2  The entry's source
  $3  The entry's where
  $4  The entry's id
  $5  The entry's model
PUB_FUN
xplat__devices__darwin__list_class() {
  __xplat__devices__darwin__list_class__report="$(mktemp)"
  __xplat__devices__darwin__report "$2" > "$__xplat__devices__darwin__list_class__report"
  __xplat__devices__darwin__candidates "$__xplat__devices__darwin__list_class__report" "$2" \
    | while read -r __xplat__devices__darwin__list_class__candidate; do
      __xplat__devices__darwin__record "$__xplat__devices__darwin__list_class__report" "$__xplat__devices__darwin__list_class__candidate" "$1" "$3" "$4" "$5"
    done \
    | __xplat__devices__darwin__one_of_each
  rm -f "$__xplat__devices__darwin__list_class__report"
}

: <<'FUN'
Prints the report that the source text $1 names. The programs are named
by their paths, because a shell that SSH starts does not have /usr/sbin
on its PATH.
FUN
__xplat__devices__darwin__report() {
  # shellcheck disable=SC2086  # the text is split into its words on purpose
  set -- $1
  case "$1" in
    system_profiler) __xplat__devices__darwin__profiler_report "$2" ;;
    ioreg) __xplat__devices__darwin__registry_report "$2" ;;
  esac
}

: <<'FUN'
Prints what system_profiler reports for the data type $1, as JSON.
FUN
__xplat__devices__darwin__profiler_report() {
  /usr/sbin/system_profiler "$1" -json 2>/dev/null
}

: <<'FUN'
Prints the entries of the I/O Registry whose class is $1, as a property
list.
FUN
__xplat__devices__darwin__registry_report() {
  /usr/sbin/ioreg -r -c "$1" -a 2>/dev/null
}

: <<'FUN'
Prints the key path of every candidate in the report file $1, one on a
line, for the source text $2.

  __xplat__devices__darwin__candidates "$file" 'system_profiler SPDisplaysDataType SPDisplaysDataType.*.spdisplays_ndrvs'
    ->  SPDisplaysDataType.0.spdisplays_ndrvs.0
        SPDisplaysDataType.0.spdisplays_ndrvs.1
FUN
__xplat__devices__darwin__candidates() {
  __xplat__devices__darwin__candidates__report="$1"
  set -f
  # shellcheck disable=SC2086  # the text is split into its words on purpose
  set -- $2
  set +f
  case "${3:-}" in
    '') __xplat__devices__darwin__elements "$__xplat__devices__darwin__candidates__report" '' ;;
    *'.*.'*) __xplat__devices__darwin__nested_elements "$__xplat__devices__darwin__candidates__report" "${3%%.\*.*}" "${3#*.\*.}" ;;
    *) __xplat__devices__darwin__elements "$__xplat__devices__darwin__candidates__report" "$3." ;;
  esac
}

: <<'FUN'
Prints the key path of every element of a list in the report file $1.
$2 is the list's key path with a dot after it, or nothing when the
report is the list.
FUN
__xplat__devices__darwin__elements() {
  __xplat__devices__darwin__elements__at=0
  while plutil -extract "$2$__xplat__devices__darwin__elements__at" raw -o - "$1" >/dev/null 2>&1; do
    printf '%s%s\n' "$2" "$__xplat__devices__darwin__elements__at"
    __xplat__devices__darwin__elements__at=$((__xplat__devices__darwin__elements__at + 1))
  done
}

: <<'FUN'
Prints the key path of every element of the lists at the key $3 of the
elements of the list at the key path $2, in the report file $1.
FUN
__xplat__devices__darwin__nested_elements() {
  __xplat__devices__darwin__elements "$1" "$2." | while read -r __xplat__devices__darwin__nested_elements__outer; do
    __xplat__devices__darwin__elements "$1" "$__xplat__devices__darwin__nested_elements__outer.$3."
  done
}

: <<'FUN'
Reads records on stdin and prints one for each class and id among them,
in the order of the class and the id.
FUN
__xplat__devices__darwin__one_of_each() {
  __xplat__devices__darwin__one_of_each__tab="$(printf '\t')"
  sort -u -t "$__xplat__devices__darwin__one_of_each__tab" -k 3,4
}

: <<'FUN'
Prints the record of the candidate at the key path $2 of the report file
$1, when the where text holds for it, and nothing otherwise.

args:
  $1  The report file
  $2  The candidate's key path
  $3  The class
  $4  The entry's where
  $5  The entry's id
  $6  The entry's model
FUN
__xplat__devices__darwin__record() {
  if [ "$(__xplat__devices__darwin__misses "$1" "$2" "$4")" -eq 0 ]; then
    printf 'device\tdarwin\t%s\t%s\t%s\t\n' \
      "$3" \
      "$(__xplat__devices__darwin__id "$1" "$2" "$5")" \
      "$(__xplat__devices__darwin__text "$1" "$2.$6")"
  fi
}

: <<'FUN'
Prints how many pairs of the where text $3 do not hold for the candidate
at the key path $2 of the report file $1.

  __xplat__devices__darwin__misses "$file" 7 'PrimaryUsagePage 1 PrimaryUsage 6'  ->  0
FUN
__xplat__devices__darwin__misses() {
  __xplat__devices__darwin__misses__report="$1"
  __xplat__devices__darwin__misses__candidate="$2"
  __xplat__devices__darwin__misses__count=0
  set -f
  # shellcheck disable=SC2086  # the text is split into its words on purpose
  set -- $3
  set +f
  while [ "$#" -ge 2 ]; do
    __xplat__devices__darwin__misses__found="$(__xplat__devices__darwin__text "$__xplat__devices__darwin__misses__report" "$__xplat__devices__darwin__misses__candidate.$1")"
    __xplat__devices__darwin__misses__count=$((__xplat__devices__darwin__misses__count + $(__xplat__devices__darwin__pair_misses "$2" "$__xplat__devices__darwin__misses__found")))
    shift 2
  done
  printf '%d\n' "$__xplat__devices__darwin__misses__count"
}

: <<'FUN'
Prints 0 when the text $2 is what a pair of a where text expects, which
is $1, and 1 when it is not. An expected * is any text that is not empty.

  __xplat__devices__darwin__pair_misses '*' ''  ->  1
FUN
__xplat__devices__darwin__pair_misses() {
  case "$1:$2" in
    '*:') printf '%d\n' 1 ;;
    '*:'*) printf '%d\n' 0 ;;
    "$2:$2") printf '%d\n' 0 ;;
    *) printf '%d\n' 1 ;;
  esac
}

: <<'FUN'
Prints the id of the candidate at the key path $2 of the report file $1:
the texts at the keys of the id text $3, with - between them. The keys
have a comma between them, because a key may have spaces.

  __xplat__devices__darwin__id "$file" 6 'VendorID,ProductID,SerialNumber'  ->  1133-49291-0001
FUN
__xplat__devices__darwin__id() {
  __xplat__devices__darwin__id__report="$1"
  __xplat__devices__darwin__id__candidate="$2"
  __xplat__devices__darwin__id__ifs="$IFS"
  IFS=,
  set -f
  # shellcheck disable=SC2086  # the text is split into its keys on purpose
  set -- $3
  set +f
  IFS="$__xplat__devices__darwin__id__ifs"
  for __xplat__devices__darwin__id__key in "$@"; do
    __xplat__devices__darwin__text "$__xplat__devices__darwin__id__report" "$__xplat__devices__darwin__id__candidate.$__xplat__devices__darwin__id__key"
  done | paste -s -d - -
}

: <<'FUN'
Prints the text at the key path $2 of the report file $1 on a line, or
nothing when the file has nothing there.
FUN
__xplat__devices__darwin__text() {
  plutil -extract "$2" raw -o - "$1" 2>/dev/null || true
}
