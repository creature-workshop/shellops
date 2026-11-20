#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/xplat/api.sh"

: <<'FRAGMENT'
Listing what a machine has plugged in, in the same words on every OS.
lib/xplat/devices/api.sh says what a device and a class are.
FRAGMENT

# CONST: The awk program that reads a lister's records.
__xplat__devices__READ="$SHELLOPS_DIR/lib/xplat/devices/devices.awk"

# CONST: The file that says, for each class, how each OS finds its devices.
__xplat__devices__CLASSES="$SHELLOPS_DIR/lib/xplat/devices/classes.yaml"

: <<'PUB_FUN'
Prints the devices of this machine, as a struct array: those of the
classes named, or of every class when none is named. The caller names no
OS: this module knows which one it runs on and how that OS is asked.

  xplat__devices__list camera display
    ->  [{os: linux, class: camera, id: /dev/v4l/by-id/usb-Example_Cam-video-index0,
           model: Example Cam, node: /dev/video2},
         {os: linux, class: display, id: HDMI-A-1, model: Example Monitor, node: ""}]
PUB_FUN
xplat__devices__list() {
  __xplat__devices__list__file="$(mktemp)"
  xplat__devices__program "$(xplat__os)" "$@" | sh > "$__xplat__devices__list__file"
  xplat__devices__read "$__xplat__devices__list__file"
  rm -f "$__xplat__devices__list__file"
}

: <<'PUB_FUN'
Prints the names of the classes classes.yaml has, as a struct array, in
the order of the alphabet.

  xplat__devices__classes  ->  [camera, display, keyboard, microphone, mouse, speaker]
PUB_FUN
xplat__devices__classes() {
  @keys __xplat__devices__classes__out "$(__xplat__devices__class_map)"
  println "$__xplat__devices__classes__out"
}

: <<'PUB_FUN'
Prints a program in plain sh that prints one record for each device of
the machine it runs on, for a machine whose OS is $1, as xplat__os names
it. The classes named after $1 are the ones it lists, and it lists every
class when none is named. The program is the lister of that OS, then one
call for each class, with what classes.yaml says for that class and OS.
A class with no entry for that OS has no call, and the program is empty
when this module has no lister for the OS. It is for a machine other than
this one, which the caller reaches itself; xplat__devices__list is for
this machine.

  xplat__devices__program linux camera | ssh box sh -s > "$file"
PUB_FUN
xplat__devices__program() {
  __xplat__devices__program__os="$1"
  shift
  __xplat__devices__program__lister="$(__xplat__devices__lister "$__xplat__devices__program__os")"
  if @defined "$__xplat__devices__program__lister"; then
    __xplat__devices__program__map="$(__xplat__devices__class_map)"
    cat "$__xplat__devices__program__lister"
    __xplat__devices__print_calls \
      "$__xplat__devices__program__os" \
      "$__xplat__devices__program__map" \
      "$(__xplat__devices__chosen_classes "$__xplat__devices__program__map" "$@")"
  fi
}

: <<'FUN'
Prints the file that has the lister of the OS $1, or nothing when this
module has no lister for that OS.
FUN
__xplat__devices__lister() {
  if [ -f "$SHELLOPS_DIR/lib/xplat/devices/$1/_list.sh" ]; then
    println "$SHELLOPS_DIR/lib/xplat/devices/$1/_list.sh"
  fi
}

: <<'FUN'
Prints classes.yaml as a struct: a map from a class to a map from an OS
to that OS's entry.
FUN
__xplat__devices__class_map() {
  @from_yaml __xplat__devices__class_map__out "$(cat "$__xplat__devices__CLASSES")" || return 1
  println "$__xplat__devices__class_map__out"
}

: <<'FUN'
Prints the classes named after $1, as a struct array, or every class of
the class map $1 when none is named.

  __xplat__devices__chosen_classes "$map" mouse  ->  [mouse]
FUN
__xplat__devices__chosen_classes() {
  __xplat__devices__chosen_classes__map="$1"
  shift
  @arr __xplat__devices__chosen_classes__out "$@"
  if @empty "$__xplat__devices__chosen_classes__out"; then
    @keys __xplat__devices__chosen_classes__out "$__xplat__devices__chosen_classes__map"
  fi
  println "$__xplat__devices__chosen_classes__out"
}

: <<'FUN'
Prints one line of sh for each class of the struct array $3 that the
class map $2 has an entry for under the OS $1. The line lists the devices
of that class.
FUN
__xplat__devices__print_calls() {
  @foreach __xplat__devices__print_call "$3" "$2" "$1"
}

: <<'FUN'
The callback __xplat__devices__print_calls runs for each class: prints
the line for the class $1 on the OS $3, from the class map $2. Prints
nothing when the class has no entry for that OS.
FUN
__xplat__devices__print_call() {
  @unwrap __xplat__devices__print_call__class "$1"
  @obj __xplat__devices__print_call__none
  @get __xplat__devices__print_call__entry "$2" ".$__xplat__devices__print_call__class.$3" "$__xplat__devices__print_call__none"
  if ! @empty "$__xplat__devices__print_call__entry"; then
    __xplat__devices__print_entry_call "$3" "$__xplat__devices__print_call__class" "$__xplat__devices__print_call__entry"
  fi
}

: <<'FUN'
Prints the line of sh that lists the devices of the class $2 on the OS
$1, with the texts of the entry $3 that classes.yaml has for them.

  ->  xplat__devices__linux__list_class 'display' 'drm/card*-*' 'attribute status connected' 'connector' 'edid' ''
FUN
__xplat__devices__print_entry_call() {
  @get __xplat__devices__print_entry_call__source "$3" '.source' ''
  @get __xplat__devices__print_entry_call__where "$3" '.where' ''
  @get __xplat__devices__print_entry_call__id "$3" '.id' ''
  @get __xplat__devices__print_entry_call__model "$3" '.model' ''
  @get __xplat__devices__print_entry_call__node "$3" '.node' ''
  printf "xplat__devices__%s__list_class '%s' '%s' '%s' '%s' '%s' '%s'\n" \
    "$1" \
    "$2" \
    "$__xplat__devices__print_entry_call__source" \
    "$__xplat__devices__print_entry_call__where" \
    "$__xplat__devices__print_entry_call__id" \
    "$__xplat__devices__print_entry_call__model" \
    "$__xplat__devices__print_entry_call__node"
}

: <<'PUB_FUN'
Prints the devices in the file $1, which has what a lister printed, as a
struct array, in the order of their records. Lines that are not device
records are passed over.

  xplat__devices__read "$file"
    ->  [{os: linux, class: camera, id: /dev/v4l/by-id/usb-Example_Cam-video-index0,
           model: Example Cam, node: /dev/video2},
         {os: linux, class: display, id: HDMI-1, model: Example Monitor, node: ""}]
PUB_FUN
xplat__devices__read() {
  @arr __xplat__devices__read__none
  @run_awk __xplat__devices__read__out "$__xplat__devices__READ" "$__xplat__devices__read__none" --arg transcript_file "$1" || return 1
  println "$__xplat__devices__read__out"
}

: <<'PUB_FUN'
Prints the devices of the struct array $1 whose class is $2, as a struct
array.

  xplat__devices__of_class "$devices" camera
PUB_FUN
xplat__devices__of_class() {
  @filter __xplat__devices__of_class__out "$1" silt__text_is .class "$2"
  println "$__xplat__devices__of_class__out"
}
