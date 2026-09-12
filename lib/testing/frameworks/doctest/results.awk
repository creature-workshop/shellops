# results.awk -- the outcome of every doctest a `cargo test --doc` run
# reports, one per line as crate, file, name and status, tab-separated.
#
# Under a crate's "Doc-tests <crate>" line rustdoc reports each doctest as
# "test <file> - <item> (line N) ... ok", the last word FAILED or ignored when
# it is; a doctest that only has to compile carries " - compile" in its name.
#
#   test src/lib.rs - add (line 5) ... FAILED
#   ->  foo<TAB>src/lib.rs<TAB>add (line 5)<TAB>FAILED

/^ *Doc-tests / {
  crate = $2
  next
}

/^test [^ ]+ - .* \.\.\. (ok|FAILED|ignored)$/ {
  status = $NF
  line = $0
  sub(/^test /, "", line)
  sub(/ \.\.\. [A-Za-z]+$/, "", line)
  file = line
  sub(/ - .*$/, "", file)
  name = line
  sub(/^[^ ]+ - /, "", name)
  print crate "\t" file "\t" name "\t" status
}
