# Detector for the structs-lint scanners (loaded via `awk -f` alongside
# scan.awk / boundary_scan.awk). Holds every @let to its @unlet: inside one
# function body, each `@let "$s" <prefix> <keys...>` line needs an
# `@unlet <prefix> <keys...>` line before the function's closing brace naming
# the same prefix and the same set of keys, and each @unlet needs the @let it
# releases. The prefix is the function's own local prefix, __<name>__ (or
# <name>__ when the name already starts with __), so two functions never bind
# under one prefix and shadow each other.
#
# A function opens on a definition line (is_func_def) and closes on the first
# line holding only `}` at the definition's indentation; house formatting puts
# that brace there, and the indent lint holds it. Definitions nest, so a
# plugin's inner roles are functions of their own. A @let outside any function
# has no closing brace to pair against and is not read. Early returns are not
# read either: a binding that leaks on an error path is the leak every
# prefixed local has, and reading every return would drown the one finding
# that matters.
#
# Findings are reported through boundary_scan's report_finding as the closing
# brace is reached, one per unmatched line, anchored to the @let or @unlet
# they concern, so the allow marker and the added-line filter read that line.
# The prefix finding is reported at the @let line as it is read.
function lint_is_violation(line) {
  if (FNR == 1) {
    reset_functions()
  }
  if (is_func_def(line)) {
    open_function(line)
    if (line ~ /}[[:space:]]*$/) {
      close_function()
    }
    return 0
  }
  if (closes_function(line)) {
    close_function()
    return 0
  }
  if (depth == 0) {
    return 0
  }
  if (line ~ /^[[:space:]]*@let[[:space:]]/) {
    read_let(line)
  } else if (line ~ /^[[:space:]]*@unlet([[:space:]]|$)/) {
    read_unlet(line)
  }
  return 0
}

# Forgets every open function: a new file starts outside all of them.
function reset_functions() {
  depth = 0
}

# Pushes the function LINE defines: its name and its indentation, with no
# @let or @unlet read yet.
function open_function(line, __name) {
  __name = line
  sub(/^[[:space:]]*(function[[:space:]]+)?/, "", __name)
  match(__name, /[A-Za-z_@][A-Za-z0-9_@]*/)
  depth++
  fn_name[depth] = substr(__name, 1, RLENGTH)
  fn_indent[depth] = indentation(line)
  let_count[depth] = 0
  unlet_count[depth] = 0
}

# True when LINE is the closing brace of the innermost open function: a line
# holding only `}`, indented as the definition was.
function closes_function(line) {
  if (depth == 0) {
    return 0
  }
  if (line !~ /^[[:space:]]*}[[:space:]]*$/) {
    return 0
  }
  return (indentation(line) == fn_indent[depth])
}

# The leading whitespace of LINE, as text, so two indentations compare exactly.
function indentation(line) {
  match(line, /^[[:space:]]*/)
  return substr(line, 1, RLENGTH)
}

# The local prefix the function NAME binds under: __<name>__, or <name>__
# when the name already starts with __. A sigil or a dot in a role name
# becomes an underscore, as a variable name allows neither.
#
#     local_prefix("hygiene_review")        ->  __hygiene_review__
#     local_prefix("__structs_lint__audit") ->  __structs_lint__audit__
function local_prefix(name) {
  gsub(/[^A-Za-z0-9_]/, "_", name)
  sub(/^_+/, "", name)
  return "__" name "__"
}

# Records the @let on LINE for the innermost function, and reports it at
# once when its prefix is not the function's own.
function read_let(line, __rest, __prefix, __keys) {
  __rest = after_struct_argument(line)
  __prefix = first_word(__rest)
  __keys = rest_words(__rest)
  let_count[depth]++
  let_line[depth, let_count[depth]] = FNR
  let_text[depth, let_count[depth]] = $0
  let_prefix[depth, let_count[depth]] = __prefix
  let_keys[depth, let_count[depth]] = __keys
  if (__prefix != local_prefix(fn_name[depth])) {
    report_finding(FNR, $0 " -- the prefix of " fn_name[depth] " is " local_prefix(fn_name[depth]))
  }
}

# Records the @unlet on LINE for the innermost function.
function read_unlet(line, __rest) {
  __rest = line
  sub(/^[[:space:]]*@unlet[[:space:]]*/, "", __rest)
  unlet_count[depth]++
  unlet_line[depth, unlet_count[depth]] = FNR
  unlet_text[depth, unlet_count[depth]] = $0
  unlet_prefix[depth, unlet_count[depth]] = first_word(__rest)
  unlet_keys[depth, unlet_count[depth]] = rest_words(__rest)
  unlet_matched[depth, unlet_count[depth]] = 0
}

# The text of a @let LINE after its struct argument: the prefix and the keys.
# The struct argument is one double- or single-quoted word, or one bare word.
function after_struct_argument(line, __rest) {
  __rest = line
  sub(/^[[:space:]]*@let[[:space:]]+/, "", __rest)
  if (__rest ~ /^"/) {
    sub(/^"([^"\\]|\\.)*"[[:space:]]*/, "", __rest)
  } else if (__rest ~ /^'/) {
    sub(/^'[^']*'[[:space:]]*/, "", __rest)
  } else {
    sub(/^[^[:space:]]+[[:space:]]*/, "", __rest)
  }
  return __rest
}

# The first whitespace-delimited word of TEXT.
function first_word(text) {
  match(text, /^[^[:space:]]+/)
  return substr(text, 1, RLENGTH)
}

# The words of TEXT after its first, as one space-separated string, cut at
# the end of the simple command: a `;`, `&&`, `||`, `|` or `&`.
function rest_words(text, __rest) {
  __rest = text
  sub(/^[^[:space:]]+[[:space:]]*/, "", __rest)
  sub(/[[:space:]]*(;|&&|\|\||\||&).*$/, "", __rest)
  gsub(/[[:space:]]+/, " ", __rest)
  sub(/[[:space:]]+$/, "", __rest)
  return __rest
}

# True when the space-separated key lists A and B name the same set of keys.
function same_keys(a, b, __na, __nb, __ka, __kb, __i, __j, __found) {
  __na = split(a, __ka, " ")
  __nb = split(b, __kb, " ")
  if (__na != __nb) {
    return 0
  }
  for (__i = 1; __i <= __na; __i++) {
    __found = 0
    for (__j = 1; __j <= __nb; __j++) {
      if (__ka[__i] == __kb[__j]) {
        __found = 1
      }
    }
    if (!__found) {
      return 0
    }
  }
  return 1
}

# Pops the innermost function, reporting each @let it holds that no @unlet
# releases exactly, and each @unlet that releases what no @let bound.
function close_function(__i) {
  for (__i = 1; __i <= let_count[depth]; __i++) {
    report_unpaired_let(__i)
  }
  for (__i = 1; __i <= unlet_count[depth]; __i++) {
    if (!unlet_matched[depth, __i]) {
      report_finding(unlet_line[depth, __i], unlet_text[depth, __i] " -- releases what no @let in " fn_name[depth] " bound")
    }
  }
  depth--
}

# Reports the I-th @let of the innermost function unless an @unlet with its
# prefix releases its keys exactly; a partner with the wrong keys is named.
function report_unpaired_let(i, __j) {
  __j = partner_of(let_prefix[depth, i])
  if (__j == 0) {
    report_finding(let_line[depth, i], let_text[depth, i] " -- no @unlet before the closing brace; add: @unlet " let_prefix[depth, i] " " let_keys[depth, i])
    return
  }
  unlet_matched[depth, __j] = 1
  if (!same_keys(let_keys[depth, i], unlet_keys[depth, __j])) {
    report_finding(let_line[depth, i], let_text[depth, i] " -- the @unlet at line " unlet_line[depth, __j] " releases " unlet_keys[depth, __j] ", not " let_keys[depth, i])
  }
}

# The index of the first unmatched @unlet of the innermost function whose
# prefix is PREFIX, or 0 when none is.
function partner_of(prefix, __j) {
  for (__j = 1; __j <= unlet_count[depth]; __j++) {
    if (!unlet_matched[depth, __j] && unlet_prefix[depth, __j] == prefix) {
      return __j
    }
  }
  return 0
}
