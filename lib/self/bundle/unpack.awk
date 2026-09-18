# Expands stdin, a code stream lib/self/bundle/codes.awk describes, back to
# the bundle as a shell program, byte for byte. A character outside the
# alphabet, a line of odd length or a code the table cannot have is what a
# stream that is no bundle looks like, and each fails naming itself.

# Empties the table down to the single bytes and forgets the phrase before.
function reset_table(__i) {
  split("", entry)
  for (__i = 1; __i < 256; __i++) {
    entry[__i] = chr[__i]
  }
  next_code = 257
  previous = ""
}

# Prints the phrase CODE stands for and learns the one the packer learned
# a code ago: the phrase before, extended by this one's first byte. A code
# one past the table is the phrase before extended by its own first byte,
# the one case the packer writes a code it has only just learned.
function decode(code, __phrase) {
  if (code == CLEAR) {
    reset_table()
    return
  }
  if (code in entry) {
    __phrase = entry[code]
  } else if (code == next_code && previous != "") {
    __phrase = previous substr(previous, 1, 1)
  } else {
    fail("code " code " names no phrase; this is not a bundle")
  }
  printf "%s", __phrase
  if (previous != "" && next_code < MAX) {
    entry[next_code++] = previous substr(__phrase, 1, 1)
  }
  previous = __phrase
}

# Decodes the two characters PAIR.
function take_pair(pair, __code) {
  __code = text_code(pair)
  if (__code < 0) {
    fail("a character outside the alphabet; this is not a bundle")
  }
  decode(__code)
}

# Decodes LINE two characters at a time.
function take_line(line, __i, __n) {
  __n = length(line)
  if (__n % 2 == 1) {
    fail("a line of odd length; this is not a bundle")
  }
  for (__i = 1; __i <= __n; __i += 2) {
    take_pair(substr(line, __i, 2))
  }
}

BEGIN {
  codes_init()
  reset_table()
}

{
  take_line($0)
}
