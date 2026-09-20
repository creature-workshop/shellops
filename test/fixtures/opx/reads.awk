# The reads under the entry named by -v test=<path> in an OPX trace map: the
# kind of question a consumer asks of OPX with rules alone and no parser.
# Loaded after lib/opx/lines.awk.

opx_role($0) == "name" { named = opx_value($0) }
opx_role($0) == "item" && named == test { print opx_value($0) }
