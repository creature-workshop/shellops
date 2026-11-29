# SHA-256 (FIPS 180-4) for the programs of this module. It holds functions
# alone. A program calls sha256_start(), gives the message to
# sha256_absorb() one byte value at a time, calls sha256_finish(), and then
# reads the digest with sha256_hex() or sha256_digest().
#
# A 32-bit word is an awk number. POSIX awk has no bitwise operators, so
# and32() works on one byte of each word at a time, and every other bitwise
# operation is arithmetic on top of it.

# Starts a new digest. Any digest in progress is discarded.
function sha256_start(__count, __values, __i) {
  if (!(63 in ROUND_CONSTANT)) {
    load_constants()
  }
  __count = split("1779033703 3144134277 1013904242 2773480762 1359893119 2600822924 528734635 1541459225", __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    HASH[__i - 1] = __values[__i] + 0
  }
  BLOCK_BYTES = 0
  MESSAGE_BYTES = 0
}

# Adds one byte, a number from 0 to 255, to the end of the message.
function sha256_absorb(byte) {
  BLOCK[BLOCK_BYTES++] = byte
  MESSAGE_BYTES++
  if (BLOCK_BYTES == 64) {
    compress()
    BLOCK_BYTES = 0
  }
}

# Ends the message. The digest is ready to read after this.
function sha256_finish(__bits) {
  __bits = MESSAGE_BYTES * 8
  sha256_absorb(128)
  while (BLOCK_BYTES != 56) {
    sha256_absorb(0)
  }
  absorb_word(int(__bits / 4294967296))
  absorb_word(__bits % 4294967296)
}

# The digest as 64 lower-case hex digits.
function sha256_hex(__out, __i) {
  __out = ""
  for (__i = 0; __i < 8; __i++) {
    __out = __out sprintf("%04x%04x", int(HASH[__i] / 65536), HASH[__i] % 65536)
  }
  return __out
}

# Fills bytes[0] to bytes[31] with the digest as byte values.
function sha256_digest(bytes, __i) {
  for (__i = 0; __i < 8; __i++) {
    bytes[4 * __i] = int(HASH[__i] / 16777216)
    bytes[4 * __i + 1] = int(HASH[__i] / 65536) % 256
    bytes[4 * __i + 2] = int(HASH[__i] / 256) % 256
    bytes[4 * __i + 3] = HASH[__i] % 256
  }
}

# Fills ROUND_CONSTANT with the 64 round constants, and POWER with the
# powers of two that the rotations divide and multiply by.
function load_constants(__count, __values, __i) {
  __count = split( \
    "1116352408 1899447441 3049323471 3921009573 961987163 1508970993 " \
    "2453635748 2870763221 3624381080 310598401 607225278 1426881987 " \
    "1925078388 2162078206 2614888103 3248222580 3835390401 4022224774 " \
    "264347078 604807628 770255983 1249150122 1555081692 1996064986 " \
    "2554220882 2821834349 2952996808 3210313671 3336571891 3584528711 " \
    "113926993 338241895 666307205 773529912 1294757372 1396182291 " \
    "1695183700 1986661051 2177026350 2456956037 2730485921 2820302411 " \
    "3259730800 3345764771 3516065817 3600352804 4094571909 275423344 " \
    "430227734 506948616 659060556 883997877 958139571 1322822218 " \
    "1537002063 1747873779 1955562222 2024104815 2227730452 2361852424 " \
    "2428436474 2756734187 3204031479 3329325298", __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    ROUND_CONSTANT[__i - 1] = __values[__i] + 0
  }
  POWER[0] = 1
  for (__i = 1; __i <= 32; __i++) {
    POWER[__i] = POWER[__i - 1] * 2
  }
}

# Adds a 32-bit word to the message as four bytes, the highest first.
function absorb_word(word) {
  sha256_absorb(int(word / 16777216))
  sha256_absorb(int(word / 65536) % 256)
  sha256_absorb(int(word / 256) % 256)
  sha256_absorb(word % 256)
}

# Mixes the 64 bytes of BLOCK into HASH.
function compress(__w, __t, __a, __b, __c, __d, __e, __f, __g, __h, __first, __second) {
  for (__t = 0; __t < 16; __t++) {
    __w[__t] = BLOCK[4 * __t] * 16777216 + BLOCK[4 * __t + 1] * 65536 + BLOCK[4 * __t + 2] * 256 + BLOCK[4 * __t + 3]
  }
  for (__t = 16; __t < 64; __t++) {
    __w[__t] = (schedule_one(__w[__t - 2]) + __w[__t - 7] + schedule_zero(__w[__t - 15]) + __w[__t - 16]) % 4294967296
  }

  __a = HASH[0]; __b = HASH[1]; __c = HASH[2]; __d = HASH[3]
  __e = HASH[4]; __f = HASH[5]; __g = HASH[6]; __h = HASH[7]

  for (__t = 0; __t < 64; __t++) {
    __first = (__h + round_one(__e) + choice(__e, __f, __g) + ROUND_CONSTANT[__t] + __w[__t]) % 4294967296
    __second = (round_zero(__a) + majority(__a, __b, __c)) % 4294967296
    __h = __g; __g = __f; __f = __e
    __e = (__d + __first) % 4294967296
    __d = __c; __c = __b; __b = __a
    __a = (__first + __second) % 4294967296
  }

  HASH[0] = (HASH[0] + __a) % 4294967296
  HASH[1] = (HASH[1] + __b) % 4294967296
  HASH[2] = (HASH[2] + __c) % 4294967296
  HASH[3] = (HASH[3] + __d) % 4294967296
  HASH[4] = (HASH[4] + __e) % 4294967296
  HASH[5] = (HASH[5] + __f) % 4294967296
  HASH[6] = (HASH[6] + __g) % 4294967296
  HASH[7] = (HASH[7] + __h) % 4294967296
}

# The function FIPS 180-4 writes as Ch: each bit of f where e has a 1, and
# of g where e has a 0. The two halves never share a bit, so they add.
function choice(e, f, g) {
  return and32(e, f) + and32(4294967295 - e, g)
}

# The function FIPS 180-4 writes as Maj: each bit that at least two of the
# three words have.
function majority(a, b, c, __both) {
  __both = and32(a, b)
  return __both + and32(c, a + b - 2 * __both)
}

# The function FIPS 180-4 writes as capital sigma 0.
function round_zero(word) {
  return xor32(xor32(rotated(word, 2), rotated(word, 13)), rotated(word, 22))
}

# The function FIPS 180-4 writes as capital sigma 1.
function round_one(word) {
  return xor32(xor32(rotated(word, 6), rotated(word, 11)), rotated(word, 25))
}

# The function FIPS 180-4 writes as small sigma 0.
function schedule_zero(word) {
  return xor32(xor32(rotated(word, 7), rotated(word, 18)), int(word / 8))
}

# The function FIPS 180-4 writes as small sigma 1.
function schedule_one(word) {
  return xor32(xor32(rotated(word, 17), rotated(word, 19)), int(word / 1024))
}

# The word rotated right by `bits` places.
function rotated(word, bits) {
  return int(word / POWER[bits]) + (word % POWER[bits]) * POWER[32 - bits]
}

# The bitwise exclusive-or of two 32-bit words.
function xor32(a, b) {
  return a + b - 2 * and32(a, b)
}

# The bitwise and of two 32-bit words.
function and32(a, b, __a3, __a2, __a1, __b3, __b2, __b1) {
  __a3 = int(a / 16777216); a -= __a3 * 16777216
  __a2 = int(a / 65536); a -= __a2 * 65536
  __a1 = int(a / 256); a -= __a1 * 256
  __b3 = int(b / 16777216); b -= __b3 * 16777216
  __b2 = int(b / 65536); b -= __b2 * 65536
  __b1 = int(b / 256); b -= __b1 * 256
  return and8(__a3, __b3) * 16777216 + and8(__a2, __b2) * 65536 + and8(__a1, __b1) * 256 + and8(a, b)
}

# The bitwise and of two bytes. Each answer is worked out once and kept in
# AND_OF_BYTES, so a short message pays only for the pairs it meets.
function and8(a, b, __key) {
  __key = a * 256 + b
  if (!(__key in AND_OF_BYTES)) {
    AND_OF_BYTES[__key] = and_bit_by_bit(a, b)
  }
  return AND_OF_BYTES[__key]
}

# The bitwise and of two bytes, one bit at a time.
function and_bit_by_bit(a, b, __out, __place) {
  __out = 0
  for (__place = 1; __place < 256; __place *= 2) {
    if (a % 2 == 1 && b % 2 == 1) {
      __out += __place
    }
    a = int(a / 2)
    b = int(b / 2)
  }
  return __out
}
