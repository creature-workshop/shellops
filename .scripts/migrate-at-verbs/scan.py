"""Counts the shapes of every @verb call site under the directories named."""

import os, re, sys
from collections import Counter
sys.path.insert(0, os.path.dirname(__file__))
from lexer import lex

PREDICATE = {"defined", "empty", "is_true", "is_false", "is_zero", "option_is", "is_valid", "validate"}
OUTPUT = {"println"}
SIDE = {"let", "unlet", "foreach", "foreachi", "load_type", "load_types", "enum"}

SHELLOPS = os.environ.get("MIGRATE_SHELLOPS")


def shell_files(root):
  for d in ["lib", "cli", "actions", "interpreter", ".scripts", "test", "hooks", "shell", "src", "scripts"]:
    p = os.path.join(root, d)
    if not os.path.isdir(p):
      continue
    for dirpath, dirs, files in os.walk(p):
      dirs[:] = [x for x in dirs if x not in (".git", "node_modules", ".ops", ".scan", ".logs") and (x != "lib" or dirpath != os.path.join(root, "test"))]
      for f in files:
        full = os.path.join(dirpath, f)
        if f.endswith((".sh", ".bats", ".bash")):
          yield full
        elif "." not in f:
          try:
            with open(full, "rb") as fh:
              head = fh.read(64)
          except OSError:
            continue
          if head.startswith(b"#!") and (b"sh" in head.split(b"\n")[0]):
            yield full
  if os.path.isfile(os.path.join(root, ".envrc")):
    yield os.path.join(root, ".envrc")

def verbs_defined(root):
  """The structs verbs, read from the shellops tree MIGRATE_SHELLOPS names, or from root."""
  base = SHELLOPS or root
  out = set()
  for f in os.listdir(os.path.join(base, "lib/structs")):
    if f.endswith(".sh"):
      for m in re.finditer(r"^@([a-z_]+)\(\)", open(os.path.join(base, "lib/structs", f)).read(), re.M):
        out.add(m.group(1))
  return out

def statement_lines(text, depth, start, end):
  """(S, E): byte offsets of the statement that holds text[start:end]."""
  S = text.rfind("\n", 0, start) + 1
  while S > 0:
    prev_end = S - 1
    prev_start = text.rfind("\n", 0, prev_end) + 1
    prev = text[prev_start:prev_end]
    if prev.rstrip().endswith("\\") or depth[S] > 0:
      S = prev_start
    else:
      break
  E = text.find("\n", end)
  if E == -1:
    E = len(text)
  while E < len(text):
    line = text[text.rfind("\n", 0, E) + 1:E]
    if line.rstrip().endswith("\\") or (E + 1 < len(text) and depth[E] > 0):
      nxt = text.find("\n", E + 1)
      E = len(text) if nxt == -1 else nxt
    else:
      break
  return S, E

def main(root):
  value = verbs_defined(root) - PREDICATE - OUTPUT - SIDE
  shapes = Counter()
  examples = {}
  files = Counter()
  for path in shell_files(root):
    text = open(path).read()
    depth, code, openers = lex(text)
    rel = os.path.relpath(path, root)
    for start, end, verb in openers:
      if not code[start]:
        shapes["in-quotes-or-comment"] += 1
        continue
      if verb not in value:
        shapes[f"non-value:{verb}"] += 1
        continue
      S, E = statement_lines(text, depth, start, end)
      stmt = text[S:E]
      first = stmt.lstrip()
      inner = text[start:end]
      nested = any(s2 > start and e2 <= end for s2, e2, v2 in openers)
      multiline = "\n" in inner
      m = re.match(r"^(\s*)((?:local|export|readonly)\s+)?([A-Za-z_][A-Za-z0-9_]*)=(\"?)\$\(@", stmt)
      whole_rhs = m and stmt[m.end()-2:].startswith(text[start:end][:len(stmt) - m.end() + 2]) and re.match(r'^"?\s*(\|\||&&|$)', text[end:E]) 
      if m and whole_rhs:
        key = "assign" + ("-multiline" if multiline else "")
      elif re.match(r"^(if|elif|while|until)\s", first):
        key = "condition:" + first.split()[0] + ("-multiline" if multiline else "")
      elif first.startswith("run "):
        key = "bats-run-embedded"
      elif re.match(r"^(case|for)\s", first):
        key = "hoist:" + first.split()[0]
      elif re.search(r"(&&|\|\|)", text[S:start].replace("||", "\x00").replace("&&", "\x00")) or "\x00" in text[S:start].replace("||", "\x00").replace("&&", "\x00"):
        key = "chain-before"
      elif "\n" in text[S:start] and not text[S:start].rstrip().endswith("\\") and depth[S] == 0 and "$(" in text[S:start]:
        key = "inside-other-subst"
      else:
        key = "hoist" + ("-multiline" if multiline else "")
      files[rel.split("/")[0]] += 1
      shapes[key] += 1
      examples.setdefault(key, []).append(f"{rel}:{text.count(chr(10), 0, start)+1}: {first.splitlines()[0][:110]}")
    # bare statements and run @verb
    for m in re.finditer(r"^([ \t]*)(run\s+(?:-\d+\s+|!\s+)?)?@([a-z_]+)\b", text, re.M):
      if not code[m.start()]:
        continue
      verb = m.group(3)
      if verb not in value:
        continue
      if depth[m.start()] > 0:
        shapes["bare-inside-subst"] += 1
        examples.setdefault("bare-inside-subst", []).append(f"{rel}:{text.count(chr(10), 0, m.start())+1}")
        continue
      key = "bats-run" if m.group(2) else "bare"
      line_end = text.find("\n", m.start())
      line = text[m.start():line_end]
      if "|" in re.sub(r"\|\|", "", line):
        key += "-pipe"
      shapes[key] += 1
      examples.setdefault(key, []).append(f"{rel}:{text.count(chr(10), 0, m.start())+1}: {line.strip()[:110]}")
    for m in re.finditer(r"@(map|mapi|reduce|reducei|find|findi|any|all|foreach|foreachi|filter|is_zero|succeeds|fails)\s+(?:[A-Za-z_][A-Za-z0-9_]*\s+)?@([a-z_]+)", text):
      if code[m.start()] and m.group(2) in value:
        shapes["value-verb-as-callback"] += 1
        examples.setdefault("value-verb-as-callback", []).append(f"{rel}:{text.count(chr(10), 0, m.start())+1}: {m.group(0)}")
  for k, v in sorted(shapes.items(), key=lambda kv: -kv[1]):
    print(f"{v:6} {k}")
  print("--- per top dir:", dict(files))
  for k in ["chain-before", "inside-other-subst", "bare-inside-subst", "bare-pipe", "bats-run-pipe", "value-verb-as-callback", "condition:elif", "condition:elif-multiline", "condition:while", "hoist:for", "in-quotes-or-comment", "bats-run-embedded"]:
    for e in examples.get(k, [])[:8]:
      print(f"  [{k}] {e}")
  return shapes

if __name__ == "__main__":
  main(sys.argv[1])
