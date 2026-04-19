
## IR Schema

JSON contract between compiler (lowering) and resolver. Every `.ops` file compiles to one IR object.

```json
{
  "$schema": "ir-v1",

  "_uses_ops": ["namespace"],
  "_uses_pipelines": ["./path/to/pipeline"],
  "_main": "group_name",

  "env": {
    "KEY": { "type": "string", "default": "value" },
    "KEY2": { "type": "int" },
    "KEY3": null,
    "KEY4": { "type": "enum(alpha,beta,production)", "list": true, "separator": "comma", "default": ["alpha","beta","production"] }
  },

  "_scripts": {
    "bin/deploy": "release",
    "bin/lint": "lint"
  },

  "group_name": [ ...steps... ],

  "decl_block.qualified.name": {
    "op": "decl_block.qualified.name",
    "key": "value",
    "needs": ["dep"]
  }
}
```

### Step Representations

```json
// Bare step
"qualified.op.name"

// Step with modifiers
{
  "op": "qualified.op.name",
  "needs": ["dep1", {"_var": "VAR_NAME"}],
  "export": "VERSION",
  "name": "my_step",
  "_invoke_args": {
    "positional": ["arg1", "arg2"],
    "named": { "threshold": 80, "overrides": {"foo.sh": 50} }
  }
}

// Block op (wrapping body)
{
  "block_op": "std.retry",
  "args": ["3"],
  "body": ["bash.bats"]
}

// if (step condition)
{
  "if": { "op": "git.bump", "export": "VERSION" },
  "then": [ ...steps... ],
  "elif": [
    { "condition": { "var": "BRANCH", "equals": "main" }, "then": [ ...steps... ] }
  ],
  "else": [ ...steps... ]
}

// if (infix condition)
{
  "if": { "_cond_type": "expr", "_expr": { "op": "condition.and", "_left": {...}, "_right": {...} } },
  "then": [ ...steps... ]
}

// try/catch/finally
{ "try": [...], "catch": [...], "finally": [...] }

// with
{ "with": { "op": "git.sign" }, "do": [...] }

// match
{
  "match": "$BRANCH",
  "arms": [
    { "pattern": "main", "then": [...] },
    { "pattern": "dev", "then": [...] }
  ],
  "default": [...]
}

// block ops
{ "block_op": "parallel.all", "args": [], "body": [...] }
{ "block_op": "parallel.any", "args": [], "body": [...] }

// each
{ "each": "linux darwin", "as": "$target", "do": [...] }

// needs-then (with optional catch for dependency failures)
{ "needs_then": { "deps": ["install", "configure"], "do": [...], "catch": { "var": "error", "do": [...] } } }

// has/missing (non-failing dependency check)
{ "has": { "deps": ["install"], "then": [...], "missing_var": "dependencies", "missing": [...] } }
```
