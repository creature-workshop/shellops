# The names of every git tree a lock pins, one per line: the run-time
# imports and the git channel's tools, each once.
#
# Input: a lock as .ops/lock holds it.

def imports:
  .dependencies.imports // {} | keys;

def tools:
  .dependencies.tools.git // {} | keys;

(imports + tools) | unique | .[]
