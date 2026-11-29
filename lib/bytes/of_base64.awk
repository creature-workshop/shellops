# Prints the byte values that base64 text (RFC 4648) encodes, one to a
# line. Reads the text on stdin. Blanks, newlines and the = padding are
# skipped. Exits 1 at any other character outside the base64 alphabet.
# Loaded after base64.awk.
#
#   dXNlcg==  ->  117, 115, 101 and 114, each on its own line

function main(line, __i, __value) {
  gsub(/[ \t\r=]/, "", line)
  for (__i = 1; __i <= length(line); __i++) {
    __value = base64_value(substr(line, __i, 1))
    if (__value < 0) {
      exit 1
    }
    take(__value)
  }
}

# Keeps the six bits of one character, and prints a byte once eight bits
# are kept.
function take(value, __spare) {
  kept = kept * 64 + value
  kept_bits += 6
  if (kept_bits >= 8) {
    kept_bits -= 8
    __spare = power_of_two(kept_bits)
    print int(kept / __spare)
    kept = kept % __spare
  }
}

# Two multiplied by itself `exponent` times, by multiplication alone, since
# not every awk is built with the ^ operator.
function power_of_two(exponent, __out) {
  __out = 1
  while (exponent-- > 0) {
    __out *= 2
  }
  return __out
}

{ main($0) }
