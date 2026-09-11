# A colour written as #rrggbb, read from stdin, as the red, green and blue
# Google's Color carries: each channel a share of 255, to three places.
#
#   #e8eaed  ->  {"red":0.91,"green":0.918,"blue":0.929}

# The value of hex digit D.
function hex_digit(d) {
  return index("0123456789abcdef", tolower(d)) - 1
}

# The 0 to 255 value of the two hex digits at position P of HEX.
function channel(hex, p) {
  return hex_digit(substr(hex, p, 1)) * 16 + hex_digit(substr(hex, p + 1, 1))
}

# VALUE as a share of 255 to three places, no trailing zero: jq 1.6 prints
# a number it passes through as a double and jq 1.7 keeps its text, so
# 0.910 reads 0.91 under one and 0.910 under the other, while 0.91 reads
# the same under both.
function share(value, __text) {
  __text = sprintf("%.3f", value / 255)
  sub(/0+$/, "", __text)
  sub(/\.$/, "", __text)
  return __text
}

{
  hex = $0
  sub(/^#/, "", hex)
  printf "{\"red\":%s,\"green\":%s,\"blue\":%s}\n", share(channel(hex, 1)), share(channel(hex, 3)), share(channel(hex, 5))
}
