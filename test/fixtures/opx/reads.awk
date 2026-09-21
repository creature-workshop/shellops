# The reads under the test named by -v test=<path> in an OPX trace map: the
# kind of question a consumer asks of OPX with rules alone and no parser.
# Loaded after lib/opx/lines.awk.

opx_depth($0) <= depth_of_test { depth_of_test = 0 }
opx_role($0) == test { depth_of_test = opx_depth($0) }
depth_of_test && !opx_role_is_quoted($0) && opx_role($0) == "item" { print opx_value($0) }
