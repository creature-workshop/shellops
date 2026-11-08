"""A shell lexer that is just enough to find `$(@verb ...)` substitutions and
the statement each one sits in: it tracks single and double quotes, `$(`
depth, comments and the bodies of heredocs."""

import re

HEREDOC = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")
SUBST_AT = re.compile(r"\$\(@([a-z_]+)(?=[\s)])")


def lex(text):
  """Per character: depth of `$(` nesting and whether the character is code
  (outside single quotes, comments and heredoc bodies). Returns (depth, code)
  lists, each as long as text, and a list of (start, end, verb) for every
  `$(@verb` opener found in code with its matching `)` index (end exclusive)."""

  n = len(text)
  depth = [0] * n
  code = [True] * n
  openers = []
  stack = []  # entries: ('paren', start, verb|None) or ('dq',)
  i = 0
  pending_heredocs = []
  in_dq = False
  dq_stack = []  # saves in_dq at each `$(`
  while i < n:
    c = text[i]
    depth[i] = len([s for s in stack if s[0] == 'paren'])
    if c == '\n':
      if pending_heredocs:
        # skip heredoc bodies, one per pending tag, in order
        j = i + 1
        for tag in pending_heredocs:
          while j < n:
            line_end = text.find('\n', j)
            if line_end == -1:
              line_end = n
            line = text[j:line_end]
            for k in range(j, min(line_end + 1, n)):
              code[k] = False
            j = line_end + 1
            if line.strip() == tag or line.lstrip('\t') == tag:
              break
        for k in range(i + 1, min(j, n)):
          code[k] = False
          depth[k] = depth[i]
        pending_heredocs = []
        i = j
        continue
      i += 1
      continue
    if not in_dq and c == '#' and (i == 0 or text[i-1] in ' \t\n;(') :
      j = text.find('\n', i)
      if j == -1:
        j = n
      for k in range(i, j):
        code[k] = False
        depth[k] = depth[i]
      i = j
      continue
    if not in_dq and c == "'" and i > 0 and text[i-1] == "$":
      j = i + 1
      while j < n and text[j] != "'":
        j += 2 if text[j] == "\\" else 1
      for k in range(i, min(j + 1, n)):
        code[k] = False
        depth[k] = depth[i]
      i = j + 1
      continue
    if not in_dq and c == "'":
      j = text.find("'", i + 1)
      if j == -1:
        j = n - 1
      for k in range(i, j + 1):
        code[k] = False
        depth[k] = depth[i]
      i = j + 1
      continue
    if c == '\\':
      if i + 1 < n:
        depth[i+1] = depth[i]
      i += 2
      continue
    if c == '"':
      in_dq = not in_dq
      i += 1
      continue
    if c == '`' and not in_dq:
      j = text.find('`', i + 1)
      if j == -1:
        j = n - 1
      i = j + 1
      continue
    if c == '$' and i + 1 < n and text[i+1] == '(':
      m = SUBST_AT.match(text, i)
      verb = m.group(1) if m else None
      stack.append(('paren', i, verb))
      dq_stack.append(in_dq)
      in_dq = False
      i += 2
      continue
    if c == '(' and not in_dq:
      stack.append(('bare', i, None))
      dq_stack.append(in_dq)
      i += 1
      continue
    if c == ')' and not in_dq and stack:
      kind, start, verb = stack.pop()
      in_dq = dq_stack.pop() if dq_stack else False
      if kind == 'paren' and verb:
        openers.append((start, i + 1, verb))
      i += 1
      continue
    if not in_dq and c == '<' and text.startswith('<<<', i):
      i += 3
      continue
    if not in_dq and c == '<' and text.startswith('<<', i):
      m = HEREDOC.match(text, i)
      if m:
        pending_heredocs.append(m.group(2))
        i = m.end()
        continue
    i += 1
  openers.sort()
  return depth, code, openers
