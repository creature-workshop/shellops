#!/bin/sh

import "$SHELLOPS_DIR/lib/bytes/api.sh"

: <<'MODULE'
Digests of binary data: SHA-256 and HMAC-SHA256, worked out in POSIX awk,
so a host needs neither sha256sum nor openssl for them. Each function reads
its message on stdin as the byte values that lib/bytes prints, and prints
the digest as 64 lower-case hex digits.

  bytes__of_text abc | digest__sha256
    -> ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad

awk hashes about 150 KB a second under mawk and about 25 KB a second under
busybox awk. That suits a string or a small file. A caller with megabytes
to hash uses sha256sum.
MODULE

# CONST: The directory of this module's awk programs.
__digest__DIR="$SHELLOPS_DIR/lib/digest"

: <<'PUB_FUN'
Reads a message on stdin as byte values and prints its SHA-256 digest
(FIPS 180-4).

  bytes__of_text test | digest__sha256
    -> 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
PUB_FUN
digest__sha256() {
  __digest__awk sha256_hex
}

: <<'PUB_FUN'
Reads a message on stdin as byte values and prints its HMAC-SHA256
(RFC 2104) under the key $1. The key is text of any length, and it may be
empty. It never appears in a command's arguments.

  bytes__of_text abc | digest__hmac_sha256 key
    -> 9c196e32dc0175f86f4b1cb89289d6619de6bee699e4c378e68309ed97a1a6ab

A caller that needs the digest as base64 converts it:

  bytes__of_hex "$digest" | bytes__base64
PUB_FUN
digest__hmac_sha256() {
  {
    bytes__of_text "$1"
    println message
    cat
  } | __digest__awk hmac_sha256
}

: <<'FUN'
Runs the awk program of this module named $1 over stdin, with the SHA-256
functions loaded ahead of it. awk reads bytes and not characters.

  __digest__awk sha256_hex  ->  awk -f sha256.awk -f sha256_hex.awk
FUN
__digest__awk() {
  LC_ALL=C awk \
    -f "$__digest__DIR/sha256.awk" \
    -f "$__digest__DIR/$1.awk"
}
