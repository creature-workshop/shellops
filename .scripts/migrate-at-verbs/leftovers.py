"""What the scripted pass leaves for a hand pass: every call still in the
printing shape, and every mark the rewrite left on a statement it could not
place.
"""

import os
import re

from lexer import lex
from rewriter import HAND_MARK
from verbs import in_structs_library, shell_files

VERB_AS_COMMAND = re.compile(r"@(is_zero|succeeds|fails)[ \t]+@([a-z_]+)")

BARE_WITH_A_VALUE_FIRST = re.compile(r"""^[ \t]*(?:run[ \t]+(?:-\d+[ \t]+|![ \t]+)?)?@([a-z_]+)[ \t]+(?=[.\[{\-0-9]|'|"(?!\$))""", re.M)


def leftovers(root, value_verbs):
  """One line per leftover under root: its file, line and what it is."""

  found = []
  for path in shell_files(root):
    if in_structs_library(root, path):
      continue

    text = open(path).read()
    relative = os.path.relpath(path, root)
    found.extend(leftovers_in(relative, text, value_verbs))

  return found


def leftovers_in(relative, text, value_verbs):
  lexed = lex(text)
  found = []
  for opener in lexed.openers:
    if lexed.code[opener.start] and opener.verb in value_verbs:
      found.append(f"{relative}:{line_of(text, opener.start)}: $(@{opener.verb} is still a substitution")

  for match in VERB_AS_COMMAND.finditer(text):
    if lexed.code[match.start()] and match.group(2) in value_verbs:
      found.append(f"{relative}:{line_of(text, match.start())}: {match.group(0)} runs a value verb as a command")

  for match in re.finditer(re.escape(HAND_MARK), text):
    found.append(f"{relative}:{line_of(text, match.start())}: {HAND_MARK}")

  for match in BARE_WITH_A_VALUE_FIRST.finditer(text):
    if lexed.code[match.start()] and match.group(1) in value_verbs:
      found.append(f"{relative}:{line_of(text, match.start())}: bare @{match.group(1)} whose first argument is a value, not a variable")

  return found


def line_of(text, position):
  return text.count("\n", 0, position) + 1
