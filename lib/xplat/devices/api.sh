#!/bin/sh

import "$SHELLOPS_DIR/lib/xplat/devices/_devices.sh"

: <<'MODULE'
Devices: what a machine has plugged in, in the same words on every OS.

xplat is the compatibility layer: it takes the way each OS and its hardware
do a thing and gives one way to ask. Code that works with one class
of device, a camera or a screen, is built on what this module lists and does
not read an OS's own lists itself.

Every OS keeps a list of its devices and reads it another way: Linux has
the kernel's classes under /sys/class and what udev knows, and macOS has
its I/O Registry and the reports of system_profiler. classes.yaml is the
map between the two: it has one entry for each class this module knows,
and under it one entry for each OS, which says where that OS has the
devices of the class and which of their fields are the id and the model.
The folder named after an OS has one lister, which lists the devices of
any entry and knows no class itself. The listers print the same records
everywhere, and one reader reads them. A further class is a further entry
in classes.yaml.

A device is a struct with five members:

  os      The OS the device is registered with, as xplat__os names it. What
          reads the device further, such as a camera's modes, depends on
          it.
  class   What the device does, in a word that is no OS's own, which is
          a key of classes.yaml: camera, display, microphone, speaker,
          keyboard or mouse. One piece of hardware is several devices
          when it does several of these: a headset is a microphone and a
          speaker, and a mouse with keys the OS reads as a keyboard is
          both.
  id      What tells the device from the others of its class on its
          machine, and stays the same when the port changes.
  model   The name the device gives itself.
  node    The file that reaches the device, when the OS has one.

A caller asks for this machine's devices by class and names no OS:

  xplat__devices__list camera

For a machine other than this one, the caller runs
xplat__devices__program there and reads what it printed here. The program
needs nothing of shellops, so the machine may be one that is reached over
SSH and has only a shell:

  os="$(xplat__os_of_kernel "$(ssh box uname -s)")"
  xplat__devices__program "$os" camera | ssh box sh -s > "$file"
  xplat__devices__read "$file"
MODULE
