#!/usr/bin/env bats
# Covers the name migrate-at-verbs gives a hoisted call. The ordinal is a
# word, so the name has no digit, and a name an earlier run minted with a
# digit is still recognized as one the migration made.

setup() {
  load helpers/setup.bash
}

@test "migrate-at-verbs: a hoisted temporary is named without a digit" {
  if ! command -v python3 >/dev/null 2>&1; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends python3
  fi

  cat > "$BATS_TEST_TMPDIR/names.py" <<'PY'
import os
import re
import sys

sys.path.insert(0, os.path.join(os.environ["SHELLOPS_DIR"], ".scripts/migrate-at-verbs"))

from patterns import ORDINAL_WORD
from repairs import hoist_nested_calls
from statements import is_generated_name, ordinal_word, temporary_name

ordinal = re.compile("^" + ORDINAL_WORD + "$")
for number in range(1, 1000):
    word = ordinal_word(number)
    if re.search(r"[0-9]", word) or ordinal.fullmatch(word) is None:
        sys.exit("ordinal " + str(number) + " is " + word)

try:
    ordinal_word(0)
    sys.exit("zero was a word")
except ValueError:
    pass

names = (
    temporary_name("merge_file", "get", 1, False),
    temporary_name("merge_file", "get", 21, False),
    temporary_name(None, "get", 2, True),
    temporary_name(None, "get", 3, False),
)
expected = (
    "__merge_file__get_first",
    "__merge_file__get_twenty_first",
    "at_second",
    "__at_third",
)
if names != expected:
    sys.exit("names " + repr(names))

for name in names:
    if re.search(r"[0-9]", name) or not is_generated_name(name):
        sys.exit("generated " + name)

kept = ("__merge_file__get_7", "at12", "__at4", "__merge_file__out", "at_out")
for name in kept:
    if not is_generated_name(name):
        sys.exit("not kept " + name)

plain = ("__merge_file__count", "at_out_extra", "merge_file", "at_12")
for name in plain:
    if is_generated_name(name):
        sys.exit("kept a plain name " + name)

body, hoists = hoist_nested_calls('printf "$(@get "$(@str x)")"', "__demo", {"get", "str"})
if hoists != ['@str __demo__str_first x', '@get __demo__get_second "$__demo__str_first"']:
    sys.exit("hoists " + repr(hoists))
if "$(@" in body or re.search(r"[0-9]", " ".join(hoists)):
    sys.exit("body " + body)
PY

  SHELLOPS_DIR="$SHELLOPS_DIR" run python3 "$BATS_TEST_TMPDIR/names.py"
  assert_success
}
