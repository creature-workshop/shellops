# Prints the HMAC-SHA256 (RFC 2104) of a message under a key, as 64
# lower-case hex digits. Reads the key on stdin as byte values, then a line
# with the one word "message", then the message as byte values. Exits 2
# when the word never arrives. Loaded after sha256.awk.
#
#   107 101 121
#   message
#   97 98 99
#     ->  9c196e32dc0175f86f4b1cb89289d6619de6bee699e4c378e68309ed97a1a6ab

function main(line) {
  if (line == "message") {
    start_inner_digest()
    return
  }
  if (reading_message) {
    absorb_values(line)
    return
  }
  keep_key_values(line)
}

# Adds every byte value on the line to the message being hashed.
function absorb_values(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    sha256_absorb(__values[__i] + 0)
  }
}

# Adds every byte value on the line to KEY.
function keep_key_values(line, __count, __values, __i) {
  __count = split(line, __values, " ")
  for (__i = 1; __i <= __count; __i++) {
    KEY[key_bytes++] = __values[__i] + 0
  }
}

# Brings the key to one block, and starts the inner digest with the key
# combined with the inner pad, 0x36.
function start_inner_digest() {
  fit_key_to_block()
  sha256_start()
  absorb_padded_key(54)
  reading_message = 1
}

# Replaces a key longer than a block with its digest, and fills a shorter
# one with zeros, so that KEY is 64 bytes.
function fit_key_to_block(__i) {
  if (key_bytes > 64) {
    sha256_start()
    for (__i = 0; __i < key_bytes; __i++) {
      sha256_absorb(KEY[__i])
    }
    sha256_finish()
    sha256_digest(KEY)
    key_bytes = 32
  }
  for (__i = key_bytes; __i < 64; __i++) {
    KEY[__i] = 0
  }
}

# Adds the 64 bytes of KEY to the message, each combined with `pad` by
# exclusive-or.
function absorb_padded_key(pad, __i) {
  for (__i = 0; __i < 64; __i++) {
    sha256_absorb(KEY[__i] + pad - 2 * and8(KEY[__i], pad))
  }
}

# Ends the inner digest and prints the outer one: the key combined with
# the outer pad, 0x5c, followed by the inner digest.
function print_outer_digest(__inner, __i) {
  sha256_finish()
  sha256_digest(__inner)
  sha256_start()
  absorb_padded_key(92)
  for (__i = 0; __i < 32; __i++) {
    sha256_absorb(__inner[__i])
  }
  sha256_finish()
  print sha256_hex()
}

END {
  if (!reading_message) {
    exit 2
  }
  print_outer_digest()
}

{ main($0) }
