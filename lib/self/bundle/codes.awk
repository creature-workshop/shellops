# What the bundle's packer and unpacker have to agree on: the LZW they speak.
# A code is twelve bits, written as two characters of a sixty-four-character
# alphabet, so a compressed bundle is printable text every awk reads back
# byte for byte. Codes 0 to 255 are the single bytes, CLEAR (256) empties
# the table, and 257 upward are the phrases learned so far; the table holds
# MAX codes and starts over past it. The bytes a tree packs to are a
# function of the tree alone, the same under every awk on every machine.
#
# Loaded before lib/self/bundle/pack.awk or lib/self/bundle/unpack.awk,
# which call codes_init from BEGIN.

# Sets the alphabet, the CLEAR and MAX codes, and chr, the byte each code
# below 256 stands for. Byte 0 is left out: a bundle is shell text and
# never holds one.
function codes_init(__i) {
  ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  CLEAR = 256
  MAX = 4096
  for (__i = 1; __i < 256; __i++) {
    chr[__i] = sprintf("%c", __i)
  }
}

# Prints the two characters CODE is written as.
function code_text(code) {
  return substr(ALPHABET, int(code / 64) + 1, 1) substr(ALPHABET, code % 64 + 1, 1)
}

# Prints the code the two characters PAIR stand for, or -1 when either
# character is outside the alphabet.
function text_code(pair, __high, __low) {
  __high = index(ALPHABET, substr(pair, 1, 1))
  __low = index(ALPHABET, substr(pair, 2, 1))
  if (__high == 0 || __low == 0) {
    return -1
  }
  return (__high - 1) * 64 + __low - 1
}

# Reports MESSAGE on stderr and exits 1: what a stream that is not a bundle
# gets, so the shell around this names the file.
function fail(message) {
  printf "bundle: %s\n", message > "/dev/stderr"
  exit 1
}
