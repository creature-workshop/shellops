# A driver for lib/opx/lines.awk: every line of an OPX document as one
# tab-separated line, "<id> <depth> <role> <leaf> <type> <value>", so a test
# can read what the library reads off each line. Loaded after lines.awk.

{
  printf "%s\t%s\t%s\t%s\t%s\t%s\n", \
    opx_id($0), opx_depth($0), opx_role($0), opx_is_leaf($0), \
    opx_type($0), opx_is_leaf($0) ? opx_value($0) : ""
}
