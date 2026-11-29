# The base64 alphabet of RFC 4648 for the programs of this module. It holds
# functions alone.

# The character that stands for a number from 0 to 63.
function base64_character(value) {
  return substr(base64_alphabet(), value + 1, 1)
}

# The number from 0 to 63 that a character stands for, or -1 when the
# character is outside the alphabet.
function base64_value(character) {
  return index(base64_alphabet(), character) - 1
}

# The 64 characters in the order of their numbers.
function base64_alphabet() {
  return "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
}
