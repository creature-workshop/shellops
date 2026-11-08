"""The rewrite of one file from the printing shape to the register shape.

A file is rewritten in passes. First every bare statement that is a value
verb, `@verb args`, answers into the function's out variable and prints it.
Then every `$(@verb args)` is rewritten, innermost first: an assignment
becomes `@verb name args`, a call in an if or while condition is inlined
before the test, a call on a case pattern's line is inlined after the
pattern, and any other call hoists to a temporary on the line above. Last,
a verb at the tail of a pipeline answers inside a brace group, and in a bats
file `run @verb` goes through the `printing` helper.
"""

import re

from lexer import lex
from statements import statement_bounds, enclosing_function, out_variable, temporary_name

HAND_MARK = "# TODO(migrate-at-verbs): finish by hand"

CONDITION_KEYWORDS = ("if", "elif", "while", "until")

KEYWORDS_NOTHING_GOES_BEFORE = ("elif", "else", "then", "do")

ASSIGNMENT_BEFORE = re.compile(
  r'(?P<indent>[ \t]*)(?P<keyword>(?:if|elif|while|until)[ \t]+)?(?P<chain>(?:(?:[^\n]|\\\n)*?(?:\|\||&&)[ \t]*(?:\\\n[ \t]*)?)?)'
  r'(?P<declaration>(?:local|export|readonly)[ \t]+)?(?P<name>[A-Za-z_]\w*)=(?P<quote>"?)')

ASSIGNMENT_AFTER = re.compile(r'"?[ \t]*(?P<suffix>(?:\\\n[ \t]*)?(?:\|\||&&|;)[^\n]*)?[ \t]*', re.S)

MULTI_LINE_ASSIGNMENT = re.compile(
  r'^(?P<indent>[ \t]*)(?P<declaration>(?:local|export|readonly)[ \t]+)?(?P<name>[A-Za-z_]\w*)="\$\(\n[ \t]*@(?P<verb>[a-z_]+)'
  r'(?P<args>(?:[^\n]*\\\n)*[^\n]*)\n[ \t]*\)"[ \t]*$', re.M)

CASE_PATTERN = re.compile(r"^[ \t]*[^\s()][^()\n]*\)[ \t]+(?=\S)")

BARE_STATEMENT = re.compile(r"^([ \t]*)@([a-z_]+)(?=\s|$)", re.M)

PIPE_TAIL = re.compile(r"((?<!\|)\|(?!\|)[ \t]*)@([a-z_]+)[ \t]+([^\n;]*?)[ \t]*$", re.M)

BATS_RUN = re.compile(r"^([ \t]*run[ \t]+(?:-\d+[ \t]+|![ \t]+)?)@([a-z_]+)\b", re.M)

SUFFIX = re.compile(r"\s*((?:\|\||&&)\s+[^\n]*?|;)\s*$")

STDOUT_REDIRECT = re.compile(r"\s(?<![0-9])>>?\s*[^\s;&|]+")

TO_DEV_NULL = re.compile(r"\s*(?<![0-9])>\s*/dev/null")


def rewrite(path, text, value_verbs):
  """The text with every call of a value verb in the register shape, and how many rewrites that took."""

  rewriter = Rewriter(path, text, value_verbs)
  return rewriter.run(), rewriter.rewrites, rewriter.flagged_lines


class Rewriter:
  def __init__(self, path, text, value_verbs):
    self.text = text
    self.value_verbs = value_verbs
    self.in_bats = path.endswith(".bats")
    self.temporaries = 0
    self.rewrites = 0
    self.flagged_lines = []
    self.left_for_hand = set()

  def run(self):
    """Every pass, in the order the module doc gives."""

    self.rewrite_bare_statements()
    self.rewrite_substitutions()
    self.rewrite_pipe_tails()
    if self.in_bats:
      self.rewrite_bats_runs()

    return self.text

  # -- substitutions -------------------------------------------------------

  def rewrite_substitutions(self):
    """Rewrites `$(@verb ...)` one at a time, innermost first, until none is left that the script can place."""

    while True:
      self.rewrite_multi_line_assignments()
      lexed = lex(self.text)
      candidate = self.innermost_candidate(lexed)
      if candidate is None:
        return

      self.rewrite_one(candidate, lexed)

  def innermost_candidate(self, lexed):
    """The first `$(@verb` that holds no other and has not been left for hand work, with its statement's bounds."""

    for opener in lexed.openers:
      if not lexed.code[opener.start] or opener.verb not in self.value_verbs:
        continue

      if self.holds_another(opener, lexed):
        continue

      first, last = statement_bounds(self.text, lexed.depth, opener.start, opener.end)
      if (opener.verb, self.text[first:last]) in self.left_for_hand:
        continue

      return opener, first, last

    return None

  def holds_another(self, opener, lexed):
    """Whether another value-verb substitution sits inside this one."""

    return any(
      inner.start > opener.start and inner.end <= opener.end and lexed.code[inner.start] and inner.verb in self.value_verbs
      for inner in lexed.openers)

  def rewrite_multi_line_assignments(self):
    """`name="$(` on one line, `@verb args` on the next and `)"` on its own line becomes `@verb name args`."""

    self.text = MULTI_LINE_ASSIGNMENT.sub(self.multi_line_assignment_replacement, self.text)

  def multi_line_assignment_replacement(self, match):
    if match.group("verb") not in self.value_verbs:
      return match.group(0)

    self.rewrites += 1
    args = trim_continuation(match.group("args"))
    declaration = declaration_line(match.group("indent"), match.group("declaration"), match.group("name"))
    return f"{declaration}{match.group('indent')}@{match.group('verb')} {match.group('name')}{separator(args)}{args}"

  def rewrite_one(self, candidate, lexed):
    """Rewrites one substitution by the shape of the statement around it."""

    opener, first, last = candidate
    call = Call(self.text, opener, first, last)
    if self.rewrite_assignment(call):
      return

    if self.rewrite_in_case_branch(call):
      return

    if self.rewrite_in_condition(call):
      return

    if self.must_be_done_by_hand(call, lexed):
      self.flag(call)
      return

    self.hoist(call)

  def rewrite_assignment(self, call):
    """`name="$(@verb args)"`, with or without a chain or a keyword before it, becomes `@verb name args`. Answers whether the statement had that shape."""

    before = ASSIGNMENT_BEFORE.fullmatch(call.before)
    after = ASSIGNMENT_AFTER.fullmatch(call.after)
    if not (before and after):
      return False

    if (before.group("quote") == '"') != call.quoted or "$(" in before.group("chain") or "`" in before.group("chain"):
      return False

    keyword = before.group("keyword") or ""
    suffix = assignment_suffix(after.group("suffix"))
    declaration = "" if keyword else declaration_line(call.indent, before.group("declaration"), before.group("name"))
    statement = f"{declaration}{call.indent}{keyword}{before.group('chain')}@{call.verb} {before.group('name')}{separator(call.args)}{call.args}{suffix}"
    self.replace(call.first, call.last, statement)
    return True

  def rewrite_in_case_branch(self, call):
    """On a case pattern's line, `pattern) ... $(@verb args) ...` becomes `pattern) @verb t args; ... $t ...`. Answers whether it did."""

    pattern = CASE_PATTERN.match(call.statement)
    if not pattern or "\n" in call.args or call.opener.start < call.first + pattern.end():
      return False

    temporary = self.temporary(call)
    head_end = after_inlined_calls(call.statement, pattern.end())
    rest = call.rest_with(head_end, temporary)
    self.replace(call.first, call.last, f"{call.statement[:head_end]}@{call.verb} {temporary}{separator(call.args)}{call.args}; {rest}")
    return True

  def rewrite_in_condition(self, call):
    """In an if, elif, while or until condition, the call runs first in the list: `if @verb t args; [ "$t" ... ]; then`. Answers whether it did."""

    if call.keyword not in CONDITION_KEYWORDS or "\n" in call.args:
      return False

    temporary = self.temporary(call)
    head_length = len(call.indent) + len(call.keyword)
    condition_start = head_length + len(call.statement[head_length:]) - len(call.statement[head_length:].lstrip())
    head_end = after_inlined_calls(call.statement, condition_start)
    rest = call.rest_with(head_end, temporary)
    self.replace(call.first, call.last, f"{call.statement[:head_end].rstrip()} @{call.verb} {temporary}{separator(call.args)}{call.args}; {rest}")
    return True

  def must_be_done_by_hand(self, call, lexed):
    """Whether hoisting above the statement would change its meaning: a keyword nothing may go before, a chain before the call, or a multi-line condition."""

    if call.keyword in KEYWORDS_NOTHING_GOES_BEFORE:
      return True

    if call.keyword in CONDITION_KEYWORDS and call.keyword != "if":
      return True

    return call.keyword != "if" and self.chained_before(call, lexed)

  def chained_before(self, call, lexed):
    """Whether a `&&` or `||` at the statement's own depth comes before the call."""

    for index in range(call.first, call.opener.start - 1):
      if lexed.code[index] and lexed.depth[index] == lexed.depth[call.first] and self.text[index:index + 2] in ("||", "&&"):
        return True

    return False

  def hoist(self, call):
    """The call moves to a temporary on the line above the statement, which reads the temporary where the call was."""

    temporary = self.temporary(call)
    hoisted = f"{call.indent}@{call.verb} {temporary}{separator(call.args)}{call.args}\n"
    reference = temporary if call.in_arithmetic else "$" + temporary
    statement = self.text[call.first:call.opener.start] + reference + self.text[call.opener.end:call.last]
    self.replace(call.first, call.last, hoisted + statement)

  def flag(self, call):
    """Marks the statement for hand work and leaves it as it is."""

    self.left_for_hand.add((call.verb, call.statement))
    self.flagged_lines.append(self.text.count("\n", 0, call.first) + 2)
    self.text = self.text[:call.first] + call.indent + HAND_MARK + "\n" + self.text[call.first:]

  def temporary(self, call):
    """A new temporary for the call, named for the function it is in."""

    self.temporaries += 1
    return temporary_name(enclosing_function(self.text, call.first), call.verb, self.temporaries, self.in_bats)

  def replace(self, first, last, statement):
    self.rewrites += 1
    self.text = self.text[:first] + statement + self.text[last:]

  # -- bare statements -----------------------------------------------------

  def rewrite_bare_statements(self):
    """A statement that is a value verb answers into the function's out variable and prints it, a stdout redirect or a pipe moving to the println."""

    position = 0
    while True:
      bare = self.next_bare_statement(position)
      if bare is None:
        return

      statement = self.bare_replacement(bare)
      self.replace(bare.first, bare.last, statement)
      position = bare.first + len(statement)

  def next_bare_statement(self, position):
    """The first bare value verb at the start of a line from position on, with its statement's bounds, or None."""

    lexed = lex(self.text)
    for match in BARE_STATEMENT.finditer(self.text, position):
      if not lexed.code[match.start()] or match.group(2) not in self.value_verbs:
        continue

      if self.continues_a_line(match.start()):
        continue

      return BareStatement(self.text, match)

    return None

  def continues_a_line(self, line_start):
    """Whether the line is the continuation of the one before it, or the verb line of a multi-line assignment."""

    if line_start == 0:
      return False

    previous = self.text[self.text.rfind("\n", 0, line_start - 1) + 1:line_start - 1].rstrip()
    return previous.endswith("\\") or previous.endswith("$(")

  def bare_replacement(self, bare):
    """`@verb args [> file] [| cmd]` becomes `@verb out args` and `println "$out" [> file] [| cmd]`; output sent to /dev/null is dropped."""

    out = out_variable(enclosing_function(self.text, bare.first), self.in_bats)
    parts = BareParts(bare)
    statement = f"{bare.indent}@{bare.verb} {out}{separator(parts.args)}{parts.args}{parts.suffix}"
    if not parts.discards:
      return f'{statement}\n{bare.indent}println "${out}"{parts.redirect}{parts.tail}'

    if parts.tail:
      return f"{statement}\n{bare.indent}true{parts.tail}"

    return statement

  # -- the last passes -----------------------------------------------------

  def rewrite_pipe_tails(self):
    """`... | @verb args` at the end of a line becomes `... | { @verb out args; println "$out"; }`."""

    self.text = PIPE_TAIL.sub(self.pipe_tail_replacement, self.text)

  def pipe_tail_replacement(self, match):
    if match.group(2) not in self.value_verbs:
      return match.group(0)

    self.rewrites += 1
    out = out_variable(enclosing_function(self.text, match.start()), self.in_bats)
    return f'{match.group(1)}{{ @{match.group(2)} {out} {match.group(3)}; println "${out}"; }}'

  def rewrite_bats_runs(self):
    """`run @verb args` becomes `run printing @verb args`, so the test still reads the answer in $output."""

    self.text = BATS_RUN.sub(self.bats_run_replacement, self.text)

  def bats_run_replacement(self, match):
    if match.group(2) not in self.value_verbs:
      return match.group(0)

    self.rewrites += 1
    return f"{match.group(1)}printing @{match.group(2)}"


class Call:
  """One `$(@verb args)` and the statement around it."""

  def __init__(self, text, opener, first, last):
    self.opener = opener
    self.verb = opener.verb
    self.first = first
    self.last = last
    self.statement = text[first:last]
    self.before = text[first:opener.start]
    self.after = text[opener.end:last]
    self.args = trim_continuation(text[opener.start + 3 + len(opener.verb):opener.end - 1])
    self.indent = re.match(r"[ \t]*", self.statement).group(0)
    self.quoted = opener.start > 0 and text[opener.start - 1] == '"' and opener.end < len(text) and text[opener.end] == '"'
    first_word = self.statement.lstrip().split(None, 1)
    self.keyword = first_word[0] if first_word else ""
    self.in_arithmetic = self.before.count("$((") > self.before.count("))")

  def rest_with(self, offset, temporary):
    """The statement from offset on, with the call replaced by the temporary."""

    rest = self.statement[offset:]
    call_at = self.opener.start - self.first - offset
    return rest[:call_at] + "$" + temporary + rest[call_at + (self.opener.end - self.opener.start):]


class BareParts:
  """A bare statement taken apart: its arguments, its chain suffix, its pipe tail, its stdout redirect, and whether it discards its output."""

  def __init__(self, bare):
    head, self.tail = split_pipeline(bare.statement)
    head, self.suffix = split_suffix(head)
    self.discards = TO_DEV_NULL.search(head) is not None
    head = TO_DEV_NULL.sub("", head)
    head, self.redirect = split_redirect(head) if not self.discards else (head, "")
    self.args = trim_continuation(head[len(bare.indent) + 1 + len(bare.verb):])


class BareStatement:
  """One bare `@verb args` statement, with its continuation lines."""

  def __init__(self, text, match):
    self.indent = match.group(1)
    self.verb = match.group(2)
    self.first = match.start()
    last = text.find("\n", self.first)
    last = len(text) if last == -1 else last
    while text[self.first:last].rstrip().endswith("\\"):
      following = text.find("\n", last + 1)
      last = len(text) if following == -1 else following

    self.last = last
    self.statement = text[self.first:last]


INLINED_CALL = re.compile(r"@[a-z_]+ [A-Za-z_]\w*[^;\n]*; ")


def after_inlined_calls(statement, offset):
  """The offset after the run of calls already inlined at offset, so a new one goes after the calls that fill what it reads."""

  while True:
    match = INLINED_CALL.match(statement, offset)
    if not match:
      return offset

    offset = match.end()


def separator(args):
  """The space between the out variable and the arguments, unless the arguments start with their own."""

  return "" if args == "" or args[0] in " \t\\" else " "


def trim_continuation(args):
  """Arguments without the trailing whitespace and the backslash that continued them onto the closing line."""

  args = args.rstrip()
  return args[:-1].rstrip() if args.endswith("\\") else args


def declaration_line(indent, declaration, name):
  """The `local name` line an assignment with a declaration keeps above the call, or nothing."""

  return f"{indent}{declaration}{name}\n" if declaration else ""


def assignment_suffix(suffix):
  """What followed the assignment, `|| return 1` or `; then`, as it goes after the call."""

  if not suffix:
    return ""

  suffix = suffix.lstrip()
  return suffix if suffix.startswith(";") else " " + suffix


def split_pipeline(statement):
  """(head, tail): the statement before the first pipe at its own depth outside double quotes, and the pipe with the rest."""

  lexed = lex(statement)
  in_double_quotes = False
  index = 0
  while index < len(statement):
    character = statement[index]
    if lexed.code[index] and character == "\\":
      index += 2
      continue

    if lexed.code[index] and character == '"':
      in_double_quotes = not in_double_quotes

    if lexed.code[index] and not in_double_quotes and lexed.depth[index] == 0 and character == "|":
      if statement[index:index + 2] == "||" or (index > 0 and statement[index - 1] == "|"):
        index += 2
        continue

      return statement[:index].rstrip(), " " + statement[index:].strip()

    index += 1

  return statement, ""


def split_suffix(head):
  """(head, suffix): the statement without a trailing `|| return 1`, `&& ...` or `;`, and that suffix."""

  match = SUFFIX.search(head)
  if not match or "\n" in match.group(0):
    return head, ""

  suffix = match.group(1).strip()
  return head[:match.start()], suffix if suffix.startswith(";") else " " + suffix


def split_redirect(head):
  """(head, redirect): the statement without its stdout redirect to a file, and that redirect; a `>` inside quotes is text."""

  lexed = lex(head)
  in_double_quotes = False
  for index, character in enumerate(head):
    if lexed.code[index] and character == '"' and (index == 0 or head[index - 1] != "\\"):
      in_double_quotes = not in_double_quotes

    match = STDOUT_REDIRECT.match(head, index)
    if match and lexed.code[index] and not in_double_quotes:
      return head[:index] + head[match.end():], match.group(0)

  return head, ""
