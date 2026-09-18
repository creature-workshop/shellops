# Compresses stdin, the bundle as a shell program, to the code stream
# lib/self/bundle/codes.awk describes: LZW over the bytes, each line read
# with its newline, sixty-four codes to an output line. The table starts
# over with a CLEAR once it holds MAX phrases, and the unpacker mirrors the
# same table one code behind, so the two never disagree on a phrase.

# Empties the table down to the single bytes.
function reset_table(__i) {
  split("", table)
  for (__i = 1; __i < 256; __i++) {
    table[chr[__i]] = __i
  }
  next_code = 257
}

# Writes CODE to the output line, and the line out once it holds
# sixty-four codes.
function emit(code) {
  out = out code_text(code)
  emitted++
  if (emitted % 64 == 0) {
    print out
    out = ""
  }
}

# Records PHRASE as the next code, or starts the table over when it is
# full: a CLEAR goes out first, so the unpacker starts over at the same
# point.
function learn(phrase) {
  if (next_code < MAX) {
    table[phrase] = next_code++
    return
  }
  emit(CLEAR)
  reset_table()
}

# Extends the phrase in hand by the byte C when the table knows the longer
# one, and otherwise writes the phrase's code, learns the longer one, and
# starts a new phrase at C.
function take(c, __longer) {
  __longer = phrase c
  if (__longer in table) {
    phrase = __longer
    return
  }
  emit(table[phrase])
  learn(__longer)
  phrase = c
}

# Feeds LINE to the packer byte by byte, then the newline that closed it.
function take_line(line, __i, __n) {
  __n = length(line)
  for (__i = 1; __i <= __n; __i++) {
    take(substr(line, __i, 1))
  }
  take("\n")
}

BEGIN {
  codes_init()
  reset_table()
  phrase = ""
  out = ""
  emitted = 0
}

{
  take_line($0)
}

END {
  if (phrase != "") {
    emit(table[phrase])
  }
  if (out != "") {
    print out
  }
}
