# lib/testing/selectors/api.sh (module)

Selectors: the plugins that answer "for these changed files, which tests",
each with the confidence its answer carries.

A selector is a plugin of kind selector (see lib/kinds/api.sh), a file
<id>.selector.op.sh defining @selector.<id>() with two roles. @confidence
prints one word of testing__selectors__CONFIDENCE: ground_truth may be the
reason a test is left out, prior is selected as it stands but is never the
last word on a file, advisory adds tests and claims nothing. @select takes
the changed files and a context ({names, added, areas, suites, attached})
and prints {tests, claimed, unclaimed}: the tests it selects by suite, the
changed files it can speak for, and the ones it cannot. A ground truth may
add known, the tests it speaks for by suite; one that names no known set
speaks for every test.

Dispatch (lib/testing/dispatch.sh) unions every selector's tests, and a file
no ground_truth or prior selector claims widens the run. When a ground truth
claims every changed file, the priors' tests are left out where a ground
truth knows them: a test no ground truth speaks for stays as the priors
selected it. A selector runs active, composed into the run, or
in shadow, recorded beside the run and composed into nothing, as the
testing config's `selectors` block sets it (testing__selectors__MODE).
Importing this module loads every selector under lib/testing/selectors.

## Public functions

### `testing__selectors__load`

Loads and registers the selector <id>, whose plugin file has been imported,
then holds its confidence to the set: a selector answering a word outside
testing__selectors__CONFIDENCE fails to load, naming the word. See kinds__load.

Usage: testing__selectors__load <id>

### `testing__selectors__load_all`

Finds and loads every selector under <root>; a root that is not a directory
holds none. Every selector loaded is held to the confidence set, as
testing__selectors__load holds one. See kinds__scan.

Usage: testing__selectors__load_all <root>

### `testing__selectors__names`

Prints the ids of every registered selector, as a struct array, in load
order.

Usage: testing__selectors__names

### `testing__selectors__confidence`

Prints the confidence the selector <id> answers with.

Usage: testing__selectors__confidence <id>

### `testing__selectors__select`

Prints what the selector <id> selects for the changed files in the context:
{tests, claimed, unclaimed}, as its @select role answers.

Usage: testing__selectors__select <id> <changed> <context>

### `testing__selectors__mode`

Prints the mode the selector <id> runs in: what the modes name for it,
active when they name nothing. Fails, naming the word, when they name one
outside the set.

  testing__selectors__mode trace '{"trace": "shadow"}'  ->  shadow
  testing__selectors__mode areas '{"trace": "shadow"}'  ->  active

args:
  $1  The selector id
  $2  The modes ({<id>: active|shadow})

| Argument | Meaning |
| --- | --- |
| `$1` | The selector id |
| `$2` | The modes ({<id>: active|shadow}) |

### `testing__selectors__selections`

Prints every registered selector's answer for the changed files in the
context, as a struct array of {id, confidence, mode, tests, claimed,
unclaimed} in load order. The mode is what the context's modes ({<id>:
active|shadow}, the testing config's `selectors` block) name for the
selector, active when they name nothing. Fails, and prints nothing, when a
selector fails to answer or a mode is outside the set.

  testing__selectors__selections '["lib/string/api.sh"]' "$context"
  ->  [{"id": "areas", "confidence": "prior", "mode": "active",
        "tests": {"unit": ["test/string.api.bats"]},
        "claimed": ["lib/string/api.sh"], "unclaimed": []}]

args:
  $1  The changed files (struct array)
  $2  The context, as @select takes it, with .modes

| Argument | Meaning |
| --- | --- |
| `$1` | The changed files (struct array) |
| `$2` | The context, as @select takes it, with .modes |

### `testing__selectors__unclaimed`

Prints the changed files no selector that may claim a file claimed, sorted:
those left over once every claim of an active ground_truth or prior
selector is taken out. An advisory selector's claim counts for nothing
here, and a shadow selector's is recorded and composed into nothing.

  testing__selectors__unclaimed "$selections" '["lib/a.sh", "stray.sh"]'  ->  ["stray.sh"]

args:
  $1  The selections (from testing__selectors__selections)
  $2  The changed files (struct array)

| Argument | Meaning |
| --- | --- |
| `$1` | The selections (from testing__selectors__selections) |
| `$2` | The changed files (struct array) |

### `testing__selectors__union`

Prints the tests the run selects: the union of every active selection's
tests, per suite and de-duplicated, {} when none selected anything. When
an active ground_truth selector claims every changed file, the priors'
tests are left out where a ground truth knows them, and a test no ground
truth speaks for stays as the priors selected it.

  testing__selectors__union "$selections" '["lib/a.sh"]'  ->  {"unit": ["test/a.bats", "test/b.bats"]}

args:
  $1  The selections (from testing__selectors__selections)
  $2  The changed files (struct array)

| Argument | Meaning |
| --- | --- |
| `$1` | The selections (from testing__selectors__selections) |
| `$2` | The changed files (struct array) |

### `testing__selectors__attribution`

The selections as the record carries them: each selector's id, confidence,
mode, the files it claimed and the tests it contributed, so an escape is
attributable to a tier and a shadow selector is judged by what it would
have run. The unclaimed lists are left off, being the complement of the
claims.

args:
  $1  The selections (from testing__selectors__selections)

| Argument | Meaning |
| --- | --- |
| `$1` | The selections (from testing__selectors__selections) |

## Private functions

- `__testing__selectors__each_id`
- `__testing__selectors__hold_confidence`
- `__testing__selectors__selection`
- `__testing__selectors__claims`

