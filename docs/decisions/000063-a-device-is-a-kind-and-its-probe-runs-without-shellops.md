# ADR.63: A device is a kind built on xplat's list of devices, and what asks a machine runs without shellops

- Status: approved
- Date: 2026-11-19
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/717
- Implementation: OPS-1865

## Context

A consumer of shellops asked its machines for their cameras and screens,
and ended with a branch for each class in five places.

Two facts shape the answer:

- The machine that is asked is often not the machine that asks. It is
  reached over SSH and may have a shell and nothing else.
- What two classes of device have in common is small: a way to list them, a
  way to tell one from another, and a line a person can read.

## Decision

xplat lists a machine's devices in the same words on every OS
(`lib/xplat/devices`): a device is `{os, class, id, model, node}`, and how
each OS is asked stays inside xplat.

A device is a kind, `device`, in `lib/devices`
([ADR.61@shellops](000061-what-a-kind-declares-and-a-plugin-defines-is-a-method.md)).
A class of device, `<name>.device.op.sh`, is built on xplat's list:

- `@summary` says what the class is.
- `@class` names the xplat class of its devices.
- `@probe` names the class's probe for an OS, a program in plain `sh` that
  prints what xplat's lister does not.
- `@read` gives the xplat devices of its xplat class with what the probe printed
  for each.
- `@identity` tells one device from the others on its machine.
- `@describe` gives the device in one line.

`devices__sha` gives a sha256 of a device's class and identity, and of a
scope such as its machine's name when the caller gives one, for use as a
key.

A lister and a probe need nothing on the machine they run on but `sh` and
the program they read the devices with. The rule is about what runs
there, not about how they are written. `devices__program` is the lister
and every probe for one OS as one program, so asking a machine is one
round trip, and `devices__found` reads what it printed.

A class reports what the device can do and decides nothing for its caller:
a camera lists every mode, and the caller picks one.

The first classes are `camera`, an xplat camera with its modes, `screen`,
an xplat display that the desktop is shown on, and `microphone`,
`speaker`, `keyboard` and `mouse`, which add nothing to their xplat classes.

## Consequences

- A consumer loops over `devices__names`, with no branch for a class.
- A new class of device is one file and what it adds to its xplat class. A new OS is one
  lister in xplat, and a probe for each class that adds something there.
- A record a probe prints begins with the name of its class, and a reader
  passes over every line that is not its own, so the probes can share one
  file.
- The first lister and probes are for Linux. The screen class answers only
  where GNOME does.
- The machine that is asked needs the programs the probes run, `v4l2-ctl`
  and `gdbus`. A probe whose program is missing prints an error in place
  of its records, and its reader finds no device.
