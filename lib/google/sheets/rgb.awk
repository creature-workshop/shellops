# A colour written as #rrggbb, read from stdin, as the red, green and blue
# Google's Color carries: each channel a share of 255, to three places.
#
#   #e8eaed  ->  {"red":0.910,"green":0.918,"blue":0.929}

# The value of hex digit D.
function hex_digit(d) {
  return index("0123456789abcdef", tolower(d)) - 1
}

# The 0 to 255 value of the two hex digits at position P of HEX.
function channel(hex, p) {
  return hex_digit(substr(hex, p, 1)) * 16 + hex_digit(substr(hex, p + 1, 1))
}

{
  hex = $0
  sub(/^#/, "", hex)
  printf "{\"red\":%.3f,\"green\":%.3f,\"blue\":%.3f}\n", channel(hex, 1) / 255, channel(hex, 3) / 255, channel(hex, 5) / 255
}
