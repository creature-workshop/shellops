# A driver for lib/testing/trace/paths.awk: each input line is
# "<path>TAB<root>", and the output line is the path normalized and its
# form relative to the root. Loaded after paths.awk.

BEGIN {
  FS = "\t"
  OFS = "\t"
}

{
  print normalize($1), relative_to(normalize($1), normalize($2))
}
