"""Rewrites every call of a structs value verb from the printing shape,
`x="$(@verb args)"`, to the register shape, `@verb x args`, across the shell
files of one repository. Run it once on a checkout, then read the leftovers it
reports and finish those by hand.

  python3 rewrite.py <repo root> [--check]
"""

import os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
from lexer import lex
from scan import shell_files, verbs_defined, statement_lines, PREDICATE, OUTPUT, SIDE

SIDE = SIDE | {"apply"}
MARK = "# TODO(shop-71): migrate by hand"
COND = ("if", "elif", "while", "until")
FUN_DEF = re.compile(r"^(@?[A-Za-z_][A-Za-z0-9_.]*)\(\)\s*\{")
CASE_PATTERN = re.compile(r"^[ \t]*[^\s()][^()\n]*\)[ \t]+(?=\S)")
HOISTED = re.compile(r"^([ \t]*)@([a-z_]+) ([A-Za-z_]\w*)(.*)$")
PRE_ASSIGN = re.compile(
  r'^(?P<indent>[ \t]*)(?P<decl>(?:local|export|readonly)[ \t]+)?(?P<name>[A-Za-z_]\w*)="\$\(\n[ \t]*@(?P<verb>[a-z_]+)(?P<args>(?:[^\n]*\\\n)*[^\n]*)\n[ \t]*\)"[ \t]*$',
  re.M)


def enclosing_function(text, pos):
  line_start = text.rfind("\n", 0, pos) + 1
  i = line_start
  while i > 0:
    i = text.rfind("\n", 0, i - 1) + 1
    end = text.find("\n", i)
    line = text[i:end if end != -1 else len(text)]
    if not line or line[0] in " \t":
      continue
    if line.startswith("#") or line.startswith(":") or line.startswith("}"):
      if line.startswith("}"):
        return None
      continue
    m = FUN_DEF.match(line)
    return m.group(1) if m else None
  return None


def var_prefix(fn):
  name = fn.lstrip("@").replace(".", "_")
  return name if name.startswith("__") else "__" + name


class Rewriter:
  def __init__(self, path, text, value):
    self.path = path
    self.text = text
    self.value = value
    self.bats = path.endswith(".bats")
    self.counter = 0
    self.skipped = set()
    self.flags = []
    self.changed = 0

  def temp(self, pos, verb):
    self.counter += 1
    fn = enclosing_function(self.text, pos)
    if fn is None:
      return f"at{self.counter}" if self.bats else f"__at{self.counter}"
    return f"{var_prefix(fn)}__{verb}_{self.counter}"

  def out_name(self, pos):
    fn = enclosing_function(self.text, pos)
    if fn is None:
      return "at_out" if self.bats else "__at_out"
    return f"{var_prefix(fn)}__out"

  # -- substitutions -------------------------------------------------------

  def run(self):
    self.bare_pass()
    while True:
      self.pre_assign()
      depth, code, openers = lex(self.text)
      cands = []
      for (s, e, v) in openers:
        if not code[s] or v not in self.value:
          continue
        if any(s2 > s and e2 <= e and code[s2] and v2 in self.value for (s2, e2, v2) in openers):
          continue
        S, E = statement_lines(self.text, depth, s, e)
        if (v, self.text[S:E]) in self.skipped:
          continue
        cands.append((s, e, v, S, E))
      if not cands:
        break
      s, e, v, S, E = cands[0]
      self.rewrite_one(s, e, v, S, E, depth, code)
    self.pipe_tail_pass()
    if self.bats:
      self.run_pass()
    return self.text

  def pre_assign(self):
    def sub(m):
      if m.group("verb") not in self.value:
        return m.group(0)
      self.changed += 1
      decl = f"{m.group('indent')}{m.group('decl')}{m.group('name')}\n" if m.group("decl") else ""
      args = m.group("args").rstrip()
      if args.endswith("\\"):
        args = args[:-1].rstrip()
      return f"{decl}{m.group('indent')}@{m.group('verb')} {m.group('name')}{sep(args)}{args}"
    self.text = PRE_ASSIGN.sub(sub, self.text)

  def rewrite_one(self, s, e, verb, S, E, depth, code):
    text = self.text
    args = text[s + 3 + len(verb):e - 1]
    args = args.rstrip()
    if args.endswith("\\"):
      args = args[:-1].rstrip()
    before = text[S:s]
    after = text[e:E]
    stmt = text[S:E]
    indent = re.match(r"[ \t]*", stmt).group(0)
    quoted = s > 0 and text[s - 1] == '"' and e < len(text) and text[e] == '"'

    m = re.fullmatch(r'(?P<indent>[ \t]*)(?P<kw>(?:if|elif|while|until)[ \t]+)?(?P<chain>(?:[^\n]*?(?:\|\||&&)[ \t]*)?)(?P<decl>(?:local|export|readonly)[ \t]+)?(?P<name>[A-Za-z_]\w*)=(?P<q>"?)', before)
    a = re.fullmatch(r'"?[ \t]*(?P<suffix>(?:\\\n[ \t]*)?(?:\|\||&&|;)[^\n]*)?[ \t]*', after, re.S)
    if m and a and (m.group("q") == '"') == quoted and "$(" not in m.group("chain") and "`" not in m.group("chain"):
      suffix = a.group("suffix") or ""
      if suffix:
        suffix = suffix.lstrip()
        suffix = suffix if suffix.startswith(";") else " " + suffix
      kw = m.group("kw") or ""
      decl = f"{indent}{m.group('decl')}{m.group('name')}\n" if m.group("decl") and not kw else ""
      new = f"{decl}{indent}{kw}{m.group('chain')}@{verb} {m.group('name')}{sep(args)}{args}{suffix}"
      self.replace(S, E, new)
      return

    first = stmt.lstrip()
    kw = first.split(None, 1)[0] if first else ""
    T = None
    pat = CASE_PATTERN.match(stmt)
    if pat and "\n" not in args and s >= S + pat.end():
      T = self.temp(S, verb)
      rest = stmt[pat.end():]
      off = s - S - pat.end()
      rest = rest[:off] + "$" + T + rest[off + (e - s):]
      self.replace(S, E, f"{pat.group(0)}@{verb} {T}{sep(args)}{args}; {rest}")
      return
    if kw in COND and "\n" not in args:
      T = self.temp(S, verb)
      rest = stmt[len(indent) + len(kw):].lstrip()
      off = s - S - (len(stmt) - len(rest))
      rest = rest[:off] + "$" + T + rest[off + (e - s):]
      self.replace(S, E, f"{indent}{kw} @{verb} {T}{sep(args)}{args}; {rest}")
      return

    chain = self.chain_before(S, s, depth, code)
    if kw in ("elif", "else", "then", "do") or (chain and kw != "if") or (kw in COND and kw != "if"):
      self.flag(S, E, verb)
      return

    T = self.temp(S, verb)
    hoisted = f"{indent}@{verb} {T}{sep(args)}{args}\n"
    new = hoisted + text[S:s] + "$" + T + text[e:E]
    self.replace(S, E, new)

  def chain_before(self, S, s, depth, code):
    i = S
    while i < s - 1:
      if code[i] and depth[i] == depth[S] and self.text[i:i+2] in ("||", "&&"):
        return True
      i += 1
    return False

  def flag(self, S, E, verb):
    self.skipped.add((verb, self.text[S:E]))
    indent = re.match(r"[ \t]*", self.text[S:E]).group(0)
    self.flags.append(self.text.count("\n", 0, S) + 2)
    self.text = self.text[:S] + indent + MARK + "\n" + self.text[S:]

  def replace(self, S, E, new):
    self.changed += 1
    self.text = self.text[:S] + new + self.text[E:]

  # -- bare statements -----------------------------------------------------

  def bare_pass(self):
    pos = 0
    while True:
      depth, code, _ = lex(self.text)
      m = None
      for cand in re.finditer(r"^([ \t]*)@([a-z_]+)(?=\s|$)", self.text[pos:], re.M):
        start = pos + cand.start()
        if not code[start] or cand.group(2) not in self.value:
          continue
        prev_end = start - 1
        prev_start = self.text.rfind("\n", 0, prev_end) + 1 if prev_end >= 0 else 0
        prev = self.text[prev_start:prev_end].rstrip() if prev_end >= 0 else ""
        if prev.endswith("\\") or prev.endswith("$("):
          continue
        m = cand
        break
      if m is None:
        break
      verb = m.group(2)
      indent = m.group(1)
      S = start
      E = self.text.find("\n", S)
      E = len(self.text) if E == -1 else E
      while self.text[S:E].rstrip().endswith("\\"):
        nxt = self.text.find("\n", E + 1)
        E = len(self.text) if nxt == -1 else nxt
      stmt = self.text[S:E]
      head, tail = split_pipe(stmt)
      head, suffix = split_suffix(head)
      discard = bool(re.search(r"(?<![0-9])>\s*/dev/null", head))
      head = re.sub(r"\s*(?<![0-9])>\s*/dev/null", "", head)
      redirect = ""
      rm = re.search(r"\s(?<![0-9])>>?\s*[^\s;&|]+", head)
      if rm and not discard:
        redirect = rm.group(0)
        head = head[:rm.start()] + head[rm.end():]
      args = head[len(indent) + 1 + len(verb):].rstrip()
      if args.endswith("\\"):
        args = args[:-1].rstrip()
      OUT = self.out_name(S)
      new = f"{indent}@{verb} {OUT}{sep(args)}{args}{suffix}"
      if not discard:
        new += f"\n{indent}println \"${OUT}\"{redirect}{tail}"
      elif tail:
        new += f"\n{indent}true{tail}"
      self.replace(S, E, new)
      pos = S + len(new)

  def pipe_tail_pass(self):
    def sub(m):
      if m.group(2) not in self.value:
        return m.group(0)
      self.changed += 1
      OUT = self.out_name(m.start())
      return f'{m.group(1)}{{ @{m.group(2)} {OUT} {m.group(3)}; println "${OUT}"; }}'
    self.text = re.sub(r"((?<!\|)\|(?!\|)[ \t]*)@([a-z_]+)[ \t]+([^\n;]*?)[ \t]*$", sub, self.text, flags=re.M)

  def run_pass(self):
    def sub(m):
      if m.group(2) not in self.value:
        return m.group(0)
      self.changed += 1
      return f"{m.group(1)}printing @{m.group(2)}"
    self.text = re.sub(r"^([ \t]*run[ \t]+(?:-\d+[ \t]+|![ \t]+)?)@([a-z_]+)\b", sub, self.text, flags=re.M)


def sep(args):
  return "" if args == "" or args[0] in " \t\\" else " "


def split_pipe(stmt):
  depth, code, _ = lex(stmt)
  i = 0
  in_dq = False
  while i < len(stmt):
    if code[i] and stmt[i] == "\\":
      i += 2
      continue
    if code[i] and stmt[i] == '"':
      in_dq = not in_dq
    if code[i] and not in_dq and depth[i] == 0 and stmt[i] == "|":
      if stmt[i:i+2] == "||" or (i > 0 and stmt[i-1] == "|"):
        i += 2
        continue
      return stmt[:i].rstrip(), " " + stmt[i:].strip()
    i += 1
  return stmt, ""


def split_suffix(head):
  m = re.search(r"\s*((?:\|\||&&)\s+[^\n]*?|;)\s*$", head)
  if m and "\n" not in m.group(0):
    suffix = m.group(1).strip()
    return head[:m.start()], suffix if suffix.startswith(";") else " " + suffix
  return head, ""


def repair_case_hoists(text):
  """Folds a hoisted call that sits above a case pattern line into that line,
  the shape an earlier run of this script left."""
  lines = text.split("\n")
  out = []
  i = 0
  while i < len(lines):
    j = i
    hoists = []
    while j < len(lines) and HOISTED.match(lines[j]) and not lines[j].rstrip().endswith("\\"):
      hoists.append(HOISTED.match(lines[j]))
      j += 1
    consumed = lambda k: f"${hoists[k].group(3)}" in lines[j] or any(f"${hoists[k].group(3)}" in h.group(4) for h in hoists[k+1:])
    if hoists and j < len(lines) and CASE_PATTERN.match(lines[j]) and all(consumed(k) for k in range(len(hoists))):
      pat = CASE_PATTERN.match(lines[j])
      calls = "; ".join(f"@{h.group(2)} {h.group(3)}{h.group(4)}" for h in hoists)
      out.append(f"{pat.group(0)}{calls}; {lines[j][pat.end():]}")
      i = j + 1
      continue
    out.append(lines[i])
    i += 1
  return "\n".join(out)


DEF_LINE = re.compile(r"^(?P<ind>[ \t]*)(?P<def>(?:function[ \t]+)?(?P<name>@?[A-Za-z_][\w.]*)\(\)[ \t]*\{[ \t]+)(?P<body>.*\S)[ \t]*\}[ \t]*$")


def out_var_for(name):
  name = name.lstrip("@").replace(".", "_")
  return (name if name.startswith("__") else "__" + name) + "__out"


def match_paren(s, i):
  d = 0
  while i < len(s):
    if s[i] == "\\":
      i += 2
      continue
    if s.startswith("$(", i):
      d += 1
      i += 2
      continue
    if s[i] == ")":
      d -= 1
      if d == 0:
        return i
    i += 1
  return -1


def repair_one_liners(text, value):
  """A function defined on one line: the hoists above it that read its
  arguments move inside, nested `$(@verb ...)` in its body hoist inside it,
  a bare @true/@false/@null gets its variable, and a trailing value verb
  answers through println."""
  lines = text.split("\n")
  out = []
  for line in lines:
    m = DEF_LINE.match(line)
    if not m:
      out.append(line)
      continue
    name = m.group("name")
    outv = out_var_for(name)
    prefix = outv[:-5]
    body = m.group("body").rstrip().rstrip(";")
    hoists = []
    while out and HOISTED.match(out[-1]) and f"${HOISTED.match(out[-1]).group(3)}" in line:
      hoists.insert(0, out.pop().strip())
    n = 0
    while True:
      inner = None
      for mm in re.finditer(r"\$\(@([a-z_]+)(?=[\s)])", body):
        if mm.group(1) not in value:
          continue
        e = match_paren(body, mm.start())
        if e > 0 and "$(@" not in body[mm.start() + 2:e]:
          inner = (mm.start(), e, mm.group(1))
          break
      if not inner:
        break
      s0, e, v = inner
      n += 1
      T = f"{prefix}__{v}_{n}"
      args = body[s0 + 3 + len(v):e].strip()
      hoists.append(f"@{v} {T}{' ' + args if args else ''}")
      body = body[:s0] + "$" + T + body[e + 1:]
    body = re.sub(r"(\s)@(true|false|null);", lambda mm: f'{mm.group(1)}@{mm.group(2)} {outv}; println "${outv}";', body)
    segs = body.split("; ")
    vm = re.match(r"@([a-z_]+)(\s+.*)?$", segs[-1].strip(), re.S)
    if vm and vm.group(1) in value and not re.match(r"\s+(__\w+__out|__\w+_\d+|at\d+|at_out)(\s|$)", vm.group(2) or " "):
      segs[-1] = f'@{vm.group(1)} {outv}{vm.group(2) or ""}; println "${outv}"'
    out.append(f"{m.group('ind')}{m.group('def')}{'; '.join(hoists + segs)}; }}")
  return "\n".join(out)


def repair_condition_order(text):
  """In a condition list of inlined calls, a call that sets a temporary
  comes before the call that reads it."""
  lines = text.split("\n")
  for i, line in enumerate(lines):
    cm = re.match(r"^([ \t]*(?:if|elif|while|until)[ \t]+)((?:@[a-z_]+ [A-Za-z_]\w*[^;]*; )+)(.*)$", line)
    if not cm:
      continue
    segs = re.findall(r"@[a-z_]+ [A-Za-z_]\w*[^;]*; ", cm.group(2))
    if len(segs) < 2:
      continue
    names = [re.match(r"@[a-z_]+ ([A-Za-z_]\w*)", s0).group(1) for s0 in segs]
    pending = list(zip(names, segs))
    ordered = []
    while pending:
      for k, (n, s0) in enumerate(pending):
        if not any(f"${o}" in s0 for o, _ in pending if o != n):
          ordered.append(s0)
          pending.pop(k)
          break
      else:
        ordered.extend(s0 for _, s0 in pending)
        pending = []
    if ordered != segs:
      lines[i] = cm.group(1) + "".join(ordered) + cm.group(3)
  return "\n".join(lines)


def repair_directives(text):
  """A shellcheck or lint directive stays directly above the command it covers."""
  pat = re.compile(r"^([ \t]*# (?:shellcheck|structs-lint|inline-comment-check)[^\n]*\n)((?:[ \t]*@[a-z_]+ [A-Za-z_]\w*[^\n]*\n)+)", re.M)
  return pat.sub(lambda m: m.group(2) + m.group(1), text)


INLINE_BARE = re.compile(r"(?P<lead>(?:\)|\bthen|\belse|\bdo|\{|;|&&|\|\|)[ \t]+)@(?P<verb>[a-z_]+)(?P<args>(?:[ \t]+[^;|&}\n]*?)?)(?P<tail>[ \t]*(?:;;|;|&&|\|\||$))")


def repair_inline_bare(text, value):
  """A bare value verb that follows a case pattern or a keyword on the same
  line, `*) @false ;;`, answers into the function's out variable and prints it."""
  depth, code, _ = lex(text)
  out = []
  pos = 0
  for m in INLINE_BARE.finditer(text):
    if m.group("verb") not in value or not code[m.start("verb")]:
      continue
    args = m.group("args")
    if re.match(r"[ \t]+(__\w+__out|__\w+_\d+|at\d+|at_out)([ \t]|$)", args + " "):
      continue
    fn = enclosing_function(text, m.start())
    outv = out_var_for(fn) if fn else "__at_out"
    out.append(text[pos:m.start()])
    out.append(f'{m.group("lead")}@{m.group("verb")} {outv}{args}; println "${outv}"{m.group("tail")}')
    pos = m.end()
  out.append(text[pos:])
  return "".join(out)


def leftovers(root, value):
  out = []
  for path in shell_files(root):
    text = open(path).read()
    depth, code, openers = lex(text)
    rel = os.path.relpath(path, root)
    for s, e, v in openers:
      if code[s] and v in value:
        out.append(f"{rel}:{text.count(chr(10), 0, s)+1}: $(@{v} still there")
    for m in re.finditer(r"@(is_zero|succeeds|fails)[ \t]+@([a-z_]+)", text):
      if code[m.start()] and m.group(2) in value:
        out.append(f"{rel}:{text.count(chr(10), 0, m.start())+1}: {m.group(0)} (value verb as a command)")
    for m in re.finditer(MARK, text):
      out.append(f"{rel}:{text.count(chr(10), 0, m.start())+1}: {MARK}")
    for m in re.finditer(r"^[ \t]*(?:run[ \t]+(?:-\d+[ \t]+|![ \t]+)?)?@([a-z_]+)[ \t]+(?=[.\[{\-0-9]|'|\"(?!\$))", text, re.M):
      if code[m.start()] and m.group(1) in value:
        out.append(f"{rel}:{text.count(chr(10), 0, m.start())+1}: bare @{m.group(1)} whose first argument is a value, not a variable")
  return out


def migrate_text(path, text, value):
  """One file, every pass: the rewrite and the repairs that follow it."""
  rw = Rewriter(path, text, value)
  new = rw.run()
  new = repair_case_hoists(new)
  new = repair_one_liners(new, value)
  new = repair_condition_order(new)
  new = repair_inline_bare(new, value)
  new = repair_directives(new)
  return new, rw


def main(root, check=False):
  value = verbs_defined(root) - PREDICATE - OUTPUT - SIDE
  total = 0
  for path in shell_files(root):
    if os.path.relpath(path, root).startswith("lib/structs/"):
      continue
    text = open(path).read()
    new, rw = migrate_text(path, text, value)
    if new != text:
      total += rw.changed
      if not check:
        open(path, "w").write(new)
      else:
        print(f"{os.path.relpath(path, root)}: {rw.changed} rewrites, {len(rw.flags)} flagged")
  print(f"rewrites: {total}")
  for line in leftovers(root, value):
    print("  leftover:", line)


if __name__ == "__main__":
  if "--file" in sys.argv:
    root = sys.argv[1]
    value = verbs_defined(root) - PREDICATE - OUTPUT - SIDE
    for path in sys.argv[sys.argv.index("--file") + 1:]:
      text = open(path).read()
      new, rw = migrate_text(path, text, value)
      open(path, "w").write(new)
      print(path, rw.changed, "rewrites", len(rw.flags), "flagged")
  elif "--repair-one-liners" in sys.argv:
    value = verbs_defined(sys.argv[1]) - PREDICATE - OUTPUT - SIDE
    n = 0
    for path in shell_files(sys.argv[1]):
      if os.path.relpath(path, sys.argv[1]).startswith("lib/structs/") and "/lint/" not in path:
        continue
      text = open(path).read()
      new = repair_one_liners(text, value)
      if new != text:
        open(path, "w").write(new)
        n += 1
        print("repaired", os.path.relpath(path, sys.argv[1]))
    print("files:", n)
  elif "--repair-inline-bare" in sys.argv:
    value = verbs_defined(sys.argv[1]) - PREDICATE - OUTPUT - SIDE
    n = 0
    for path in shell_files(sys.argv[1]):
      if os.path.relpath(path, sys.argv[1]).startswith("lib/structs/") and "/lint/" not in path:
        continue
      text = open(path).read()
      new = repair_inline_bare(text, value)
      if new != text:
        open(path, "w").write(new)
        n += 1
        print("repaired", os.path.relpath(path, sys.argv[1]))
    print("files:", n)
  elif "--repair-case" in sys.argv:
    for path in shell_files(sys.argv[1]):
      text = open(path).read()
      new = repair_case_hoists(text)
      if new != text:
        open(path, "w").write(new)
        print("repaired", os.path.relpath(path, sys.argv[1]))
  else:
    main(sys.argv[1], "--check" in sys.argv)
