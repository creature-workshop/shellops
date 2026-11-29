#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/digest/api.sh" \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/xplat/api.sh" \
  "$SHELLOPS_DIR/lib/xplat/devices/api.sh"

: <<'FRAGMENT'
The kind device: its methods, loading its classes, and asking a machine for
every device it has. lib/devices/api.sh says what a class is.
FRAGMENT

__devices__METHODS="summary class probe read identity describe"
__devices__REQUIRED="summary class probe read identity describe"

: <<'PUB_FUN'
Loads and registers the class <name>, whose plugin file has been imported.
See kinds__load.
PUB_FUN
devices__load() {
  kinds__load device "$1" "$__devices__METHODS" "$__devices__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every class under <root>. See kinds__scan.
PUB_FUN
devices__load_devices() {
  kinds__scan device "$1" "$__devices__METHODS" "$__devices__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every class, as a struct array, in load order.
PUB_FUN
devices__names() {
  kinds__names device
}

: <<'PUB_FUN'
Prints the class <name>'s @summary: what the class's devices are, in one
line.
PUB_FUN
devices__summary() {
  kinds__call device "$1" summary
}

: <<'PUB_FUN'
Prints the xplat class of the devices of the class <name>.
PUB_FUN
devices__class() {
  kinds__call device "$1" class
}

: <<'PUB_FUN'
Prints the class <name>'s probe for the OS <os>, the plain sh program that
prints its records on a machine of that OS. Prints nothing when the class
has no probe for that OS.

Usage: devices__probe <name> <os>
PUB_FUN
devices__probe() {
  kinds__call device "$1" probe "$2"
}

: <<'PUB_FUN'
Runs the class <name>'s @read: prints the class's devices as a struct array,
from the xplat devices <devices> of the class's xplat class and the file <file>,
which has what the class's probe printed.

Usage: devices__read <name> <devices> <file>
PUB_FUN
devices__read() {
  kinds__call device "$1" read "$2" "$3"
}

: <<'PUB_FUN'
Prints the text that tells the device <device> of the class <name> from the
others on its machine.

Usage: devices__identity <name> <device>
PUB_FUN
devices__identity() {
  kinds__call device "$1" identity "$2"
}

: <<'PUB_FUN'
Prints a sha256 that names the device <device> of the class <name>, as 64
hex digits, for use as a key. It is made from the class and the device's
identity, so the same device has the same sha every time it is read, and
two devices of a machine never share one. A caller that keeps the devices
of several machines under one set of keys gives the machine's name as
<scope>, and the sha is then made from that as well.

  devices__sha camera "$camera"         ->  9c1f...e07a
  devices__sha camera "$camera" kaitos  ->  41b8...2d6c

Usage: devices__sha <name> <device> [scope]
PUB_FUN
devices__sha() {
  printf '%s\n%s\n%s\n' "${3:-}" "$1" "$(devices__identity "$1" "$2")" | bytes__of_stdin | digest__sha256
}

: <<'PUB_FUN'
Prints the device <device> of the class <name> in one line, for a person.

Usage: devices__describe <name> <device>
PUB_FUN
devices__describe() {
  kinds__call device "$1" describe "$2"
}

: <<'PUB_FUN'
Prints one plain sh program for the OS <os>: xplat's lister, then the
probe of every class, one after the other. A caller runs it on the machine it asks, with
sh, and keeps what it prints. The OS is this machine's when none is given;
for another machine, xplat__os_of_kernel names it from what uname -s
prints there. A class with no probe for that OS adds nothing.

  devices__program | sh > "$file"
  devices__program "$(xplat__os_of_kernel "$(ssh box uname -s)")" | ssh box sh -s > "$file"

Usage: devices__program [os]
PUB_FUN
devices__program() {
  __devices__program__os="${1:-$(xplat__os)}"
  xplat__devices__program "$__devices__program__os"
  @foreach __devices__print_probe "$(devices__names)" "$__devices__program__os"
}

: <<'PUB_FUN'
Prints every device in <file>, which has what devices__program printed on
one machine, as a struct with one array for each class.

  devices__found "$file"  ->  {camera: [...], screen: [...]}
PUB_FUN
devices__found() {
  @obj __devices__found__none
  @reduce __devices__found__out \
    __devices__add_class \
    "$(devices__names)" \
    "$__devices__found__none" \
    "$(xplat__devices__read "$1")" \
    "$1"
  println "$__devices__found__out"
}

: <<'FUN'
The callback devices__program runs for each class: prints the probe the
class $1 has for the OS $2, or nothing when it has none.
FUN
__devices__print_probe() {
  @unwrap __devices__print_probe__name "$1"
  devices__probe "$__devices__print_probe__name" "$2"
}

: <<'FUN'
The callback devices__found reduces the classes with: gives the struct so
far $2 with the devices of the class $3 under the class's name. The class
reads them from the xplat devices $4 of its xplat class and the file $5.
FUN
__devices__add_class() {
  @unwrap __devices__add_class__name "$3"
  __devices__add_class__class="$(devices__class "$__devices__add_class__name")"
  __devices__add_class__devices="$(xplat__devices__of_class "$4" "$__devices__add_class__class")"
  @set "$1" "$2" ".$__devices__add_class__name" "$(devices__read "$__devices__add_class__name" "$__devices__add_class__devices" "$5")"
}

devices__load_devices "$SHELLOPS_DIR/lib"
