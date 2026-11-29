#!/bin/sh

import "$SHELLOPS_DIR/lib/bytes/api.sh"

: <<'MODULE'
Random values: bytes, a token, a UUID and a number. They come from the
system's random device. A host that has no such device gets them from
awk's own generator, seeded from the clock and the process id. Those
values make a name unique, and they are never fit to be a secret.
MODULE

# CONST: The directory of this module's awk programs.
__random__DIR="$SHELLOPS_DIR/lib/random"

# CONST: The system's random device. A test points it at a path that does not exist.
__random__DEVICE=/dev/urandom

: <<'PUB_FUN'
Prints $1 random bytes as the byte values that lib/bytes reads.

  random__bytes 4  ->  201 7 58 140
PUB_FUN
random__bytes() {
  if [ -r "$__random__DEVICE" ]; then
    od -An -v -N "$1" -tu1 "$__random__DEVICE"
    return
  fi
  __random__clock_bytes "$1"
}

: <<'PUB_FUN'
Prints a random token as lower-case hex digits: 32 digits, or two for each
of the $1 bytes asked for. It serves as a nonce, an idempotency key or
part of a temporary name.

  random__token    ->  3f9a0c5e7b1d24866ae0915cd2f47b03
  random__token 4  ->  c9073a8c
PUB_FUN
random__token() {
  random__bytes "${1:-16}" | bytes__hex
}

: <<'PUB_FUN'
Prints a random version 4 UUID (RFC 9562).

  random__uuid  ->  3f9a0c5e-7b1d-4486-aae0-915cd2f47b03
PUB_FUN
random__uuid() {
  random__bytes 16 | __random__awk uuid
}

: <<'PUB_FUN'
Prints a random whole number from 0 to 4294967295. It serves as a seed.

  random__number  ->  2931084477
PUB_FUN
random__number() {
  random__bytes 4 | __random__awk number
}

: <<'FUN'
Runs the awk program $1 of this module over the byte values on stdin.
FUN
__random__awk() {
  LC_ALL=C awk -f "$__random__DIR/$1.awk"
}

: <<'FUN'
Prints $1 byte values from awk's generator, for a host with no random
device. The seed is made from the clock and the id of a process started
for this call, so two calls in the same second print different bytes.

  __random__clock_bytes 2  ->  two numbers from 0 to 255, each on its own line
FUN
__random__clock_bytes() {
  __random__clock_bytes__now="$(date +%s)"
  __random__clock_bytes__pid="$(sh -c 'echo "$$"')"
  __random__clock_bytes__seed="$(( (__random__clock_bytes__now * 4194304 + __random__clock_bytes__pid) % 2147483647 ))"
  awk \
    -v count="$1" \
    -v seed="$__random__clock_bytes__seed" \
    -f "$__random__DIR/clock_bytes.awk"
}
