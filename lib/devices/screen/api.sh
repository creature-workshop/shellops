#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The screen class of device: a display the desktop is shown on.

xplat lists every display that is connected. A screen is one the desktop
is shown on, under the name the desktop has for it, which is the name a
program that records or arranges screens asks for. The machine's primary
screen is the first:

  {os: linux, class: display, id: HDMI-1, model: EXA Example Monitor}

The desktop and the kernel do not always name a connector alike, HDMI-1
and HDMI-A-1 for example, so a screen's id is the desktop's name and not
the id of the xplat display.
MODULE

# CONST: The awk program that reads a screen probe's records.
__devices__screen__READ="$SHELLOPS_DIR/lib/devices/screen/screen.awk"

: <<'PUB_FUN'
Prints the screen probe for the OS $1, as xplat names it: a program in
plain sh that is the functions that probe on that OS, then the call that
runs them. Prints nothing when there is no screen probe for that OS.

  devices__screen__probe linux | ssh box sh -s > "$file"
PUB_FUN
devices__screen__probe() {
  __devices__screen__probe__file="$SHELLOPS_DIR/lib/devices/screen/$1/_probe.sh"
  if [ -f "$__devices__screen__probe__file" ]; then
    cat "$__devices__screen__probe__file"
    println "devices__screen__${1}__probe"
  fi
}

: <<'PUB_FUN'
Prints the screens in the file $2, which has what a screen probe printed,
as a struct array in the order of their records. Each has the OS of the
xplat displays $1, a struct array, and the xplat class display.
PUB_FUN
devices__screen__read() {
  @get __devices__screen__read__os "$1" '.[0].os' ''
  @run_awk __devices__screen__read__out "$__devices__screen__READ" "$1" \
    --arg transcript_file "$2" \
    --arg os "$__devices__screen__read__os" \
    || return 1
  println "$__devices__screen__read__out"
}

: <<'PUB_FUN'
Prints what tells the screen $1 from the others on its machine: its id,
the name the desktop has for its connector.
PUB_FUN
devices__screen__identity() {
  @get __devices__screen__identity__out "$1" '.id'
  println "$__devices__screen__identity__out"
}

: <<'PUB_FUN'
Prints the screen $1 in one line.

  ->  EXA Example Monitor at HDMI-1
PUB_FUN
devices__screen__describe() {
  @get __devices__screen__describe__model "$1" '.model'
  @get __devices__screen__describe__id "$1" '.id'
  println "$__devices__screen__describe__model at $__devices__screen__describe__id"
}
