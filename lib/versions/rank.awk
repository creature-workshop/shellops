# The rank of each release name on stdin, as a sort key: a fixed-width line
# that byte order sorts the way lib/versions/api.sh ranks release names, then
# a tab, then the name as it was read. A line that is not a release name
# prints nothing. The tiers arrive in certification order in tiers, space
# separated.
#
#   printf '%s\n' 1.2.0 1.2.0-3.rc v1.2.0-dev nightly \
#     | awk -v tiers="dev alpha beta rc" -f rank.awk
#     ->  0000000001.0000000002.0000000000.2.0000000000.0000000000	1.2.0
#         0000000001.0000000002.0000000000.0.0000000003.0000000000	1.2.0-3.rc
#         0000000001.0000000002.0000000000.1.0000000000.0000000000	v1.2.0-dev

function is_release_name(name) {
  return name ~ /^v?[0-9]+\.[0-9]+\.[0-9]+(-([A-Za-z]+(\.[0-9]+)?|[0-9]+\.[A-Za-z]+))?$/
}

# The place of a tier among the tiers, dev at 0; a word naming no tier ranks
# with dev.
function tier_rank(word, __i) {
  for (__i = 1; __i <= tier_count; __i++) {
    if (tier[__i] == word) {
      return __i - 1
    }
  }
  return 0
}

# The key's last three fields from the prerelease part of a name: the form's
# rank, then what orders names of that form, then the increment. A clean
# version, whose part is empty, ranks above every form.
function prerelease_key(pre, __piece, __count) {
  if (pre == "") {
    return sprintf("2.%010d.%010d", 0, 0)
  }
  __count = split(pre, __piece, ".")
  if (__piece[1] ~ /^[0-9]+$/) {
    return sprintf("0.%010d.%010d", __piece[1], 0)
  }
  if (__count == 1) {
    return sprintf("1.%010d.%010d", tier_rank(__piece[1]), 0)
  }
  return sprintf("1.%010d.%010d", tier_rank(__piece[1]), __piece[2])
}

# The key of a release name: its three numbers, then its prerelease key.
function release_key(name, __bare, __pre, __at, __number) {
  __bare = name
  sub(/^v/, "", __bare)
  __pre = ""
  __at = index(__bare, "-")
  if (__at > 0) {
    __pre = substr(__bare, __at + 1)
    __bare = substr(__bare, 1, __at - 1)
  }
  split(__bare, __number, ".")
  return sprintf("%010d.%010d.%010d.%s", __number[1], __number[2], __number[3], prerelease_key(__pre))
}

BEGIN {
  tier_count = split(tiers, tier, " ")
}

is_release_name($0) {
  printf "%s\t%s\n", release_key($0), $0
}
