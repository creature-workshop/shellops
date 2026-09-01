# Numeric elements summed, printed the way jq prints a computed number.
# Null elements pass (jq's + treats null as identity) and an empty array is
# 0; any other element type is fatal.

# The total over the array's elements.
function sum_total(root, __total, __i, __child, __kind) {
  __total = 0
  for (__i = 1; __i <= J_N[root]; __i++) {
    __child = J_CHILD[root, __i]
    __kind = J_TYPE[__child]
    if (__kind == "number") {
      __total += J_RAW[__child] + 0
    } else if (__kind != "null") {
      json_must(json_fail("sum of a " __kind))
    }
  }
  return __total
}

# Splits non-negative x into its shortest decimal form that reads back as
# the same double: parts["digits"] gets the digits (no point, no trailing
# zeros) and parts["decpt"] where the point goes, counted from the front --
# 10.5 becomes digits "105", decpt 2.
function sum_parts(x, parts, __precision, __text, __half) {
  for (__precision = 0; __precision < 17; __precision++) {
    __text = sprintf("%." __precision "e", x)
    if (__text + 0 == x) {
      break
    }
  }
  split(__text, __half, /e/)
  gsub(/\./, "", __half[1])
  parts["digits"] = __half[1]
  parts["decpt"] = __half[2] + 1
}

# The digits as d.ddde[+-]XX with the point after the first digit -- how jq
# prints a magnitude whose plain spelling would be mostly zeros.
function sum_exponent_form(digits, decpt, __mantissa) {
  __mantissa = substr(digits, 1, 1)
  if (length(digits) > 1) {
    __mantissa = __mantissa "." substr(digits, 2)
  }
  return __mantissa sprintf("e%+03d", decpt - 1)
}

# The digits with the point placed at decpt, zeros filling any gap between
# the point and the digits on either side.
function sum_plain_form(digits, decpt, __out, __i) {
  if (decpt <= 0) {
    __out = "0."
    for (__i = 0; __i > decpt; __i--) {
      __out = __out "0"
    }
    return __out digits
  }
  if (decpt >= length(digits)) {
    __out = digits
    for (__i = length(digits); __i < decpt; __i++) {
      __out = __out "0"
    }
    return __out
  }
  return substr(digits, 1, decpt) "." substr(digits, decpt + 1)
}

# x printed the way jq prints a computed double: the shortest decimal that
# reads back as the same value, in plain notation unless the point strays
# more than 4 places below or 15 above the digits (jq's dtoa thresholds).
# The default OFMT ("%.6g") would silently round anything longer.
function sum_number_text(x, __parts) {
  if (x < 0) {
    return "-" sum_number_text(-x)
  }
  sum_parts(x, __parts)
  if (__parts["decpt"] <= -4 || __parts["decpt"] > length(__parts["digits"]) + 15) {
    return sum_exponent_form(__parts["digits"], __parts["decpt"])
  }
  return sum_plain_form(__parts["digits"], __parts["decpt"])
}

{ J_BUF = J_BUF $0 "\n" }
END {
  print sum_number_text(sum_total(json_doc()))
}
