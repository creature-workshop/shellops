#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
What a class of device does when it adds nothing to its xplat class: its
devices are the xplat devices of the xplat class, as xplat listed them, and it
has no probe. The microphone, speaker, keyboard and mouse classes are
like this.

  {os: linux, class: mouse, id: Example_Mouse_0001, model: Example Mouse, node: /dev/input/event7}
MODULE

: <<'PUB_FUN'
Prints the xplat devices $1, a struct array, as they are.
PUB_FUN
devices__plain__read() {
  println "$1"
}

: <<'PUB_FUN'
Prints what tells the device $1 from the others of its class on its
machine: its id.
PUB_FUN
devices__plain__identity() {
  @get __devices__plain__identity__out "$1" '.id'
  println "$__devices__plain__identity__out"
}

: <<'PUB_FUN'
Prints the device $1 in one line.

  ->  Example Mouse at Example_Mouse_0001
PUB_FUN
devices__plain__describe() {
  @get __devices__plain__describe__model "$1" '.model'
  @get __devices__plain__describe__id "$1" '.id'
  println "$__devices__plain__describe__model at $__devices__plain__describe__id"
}
